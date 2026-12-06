import Foundation

protocol GeminiClientProtocol: Sendable {
    func validateAPIKey(_ apiKey: String) async throws -> [GeminiModelInfo]
    func fetchAvailableModels() async throws -> [GeminiModelInfo]
    func verifyMissionPhoto(
        jpegData: Data,
        mission: MissionConfiguration,
        modelID: String,
        captureDate: Date
    ) async throws -> GeminiVerificationPayload
}

/// Direct HTTPS client for the Google Gemini REST API (`generativelanguage.googleapis.com/v1beta`).
/// Uses the user's own Keychain-stored API key via the `x-goog-api-key` header.
/// Never logs API keys or image payloads.
final class GeminiAPIService: GeminiClientProtocol, @unchecked Sendable {
    static let baseURL = URL(string: "https://generativelanguage.googleapis.com/v1beta")!

    private let session: URLSession
    private let keychain: KeychainManaging

    init(session: URLSession = GeminiAPIService.makeDefaultSession(), keychain: KeychainManaging = KeychainService()) {
        self.session = session
        self.keychain = keychain
    }

    static func makeDefaultSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 45
        config.waitsForConnectivity = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }

    func validateAPIKey(_ apiKey: String) async throws -> [GeminiModelInfo] {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GeminiAPIError.missingAPIKey
        }
        return try await fetchModels(usingAPIKey: trimmed)
    }

    func fetchAvailableModels() async throws -> [GeminiModelInfo] {
        guard let apiKey = try keychain.loadGeminiAPIKey(), !apiKey.isEmpty else {
            throw GeminiAPIError.missingAPIKey
        }
        return try await fetchModels(usingAPIKey: apiKey)
    }

    func verifyMissionPhoto(
        jpegData: Data,
        mission: MissionConfiguration,
        modelID: String,
        captureDate: Date = Date()
    ) async throws -> GeminiVerificationPayload {
        guard let apiKey = try keychain.loadGeminiAPIKey(), !apiKey.isEmpty else {
            throw GeminiAPIError.missingAPIKey
        }

        let sanitizedModel = sanitizeModelID(modelID)
        let endpoint = Self.baseURL.appendingPathComponent("models/\(sanitizedModel):generateContent")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let prompt = GeminiPromptBuilder.buildPrompt(for: mission, captureDate: captureDate)
        let payload = GeminiGenerateContentRequest(
            contents: [
                .init(
                    role: "user",
                    parts: [
                        .textPart(prompt),
                        .imagePart(mimeType: "image/jpeg", base64Data: jpegData.base64EncodedString())
                    ]
                )
            ],
            generationConfig: .init(
                temperature: 0.1,
                responseMimeType: "application/json",
                responseSchema: GeminiPromptBuilder.verificationSchema
            )
        )

        request.httpBody = try JSONEncoder().encode(payload)

        let (data, httpResponse) = try await performRequest(request)
        try validateHTTPStatus(httpResponse, data: data)

        let responseDTO: GeminiGenerateContentResponse
        do {
            responseDTO = try JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data)
        } catch {
            throw GeminiAPIError.malformedVerificationJSON("Invalid top-level API response envelope.")
        }

        if let apiError = responseDTO.error {
            throw mapAPIError(statusCode: apiError.code ?? httpResponse.statusCode, message: apiError.message ?? "Unknown Gemini error")
        }

        guard let rawText = responseDTO.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawText.isEmpty else {
            throw GeminiAPIError.emptyResponse
        }

        return try Self.parseVerificationPayload(from: rawText)
    }

    static func parseVerificationPayload(from rawText: String) throws -> GeminiVerificationPayload {
        let cleaned = stripMarkdownCodeFences(rawText)
        guard let jsonData = cleaned.data(using: .utf8) else {
            throw GeminiAPIError.malformedVerificationJSON("Response text could not be encoded as UTF-8.")
        }

        do {
            let decoded = try JSONDecoder().decode(GeminiVerificationPayload.self, from: jsonData)
            guard decoded.confidence.isFinite, decoded.confidence >= 0.0, decoded.confidence <= 1.0 else {
                throw GeminiAPIError.malformedVerificationJSON("Confidence must be a finite number between 0.0 and 1.0.")
            }
            let trimmedReason = decoded.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedReason.isEmpty else {
                throw GeminiAPIError.malformedVerificationJSON("Verification reason was empty.")
            }
            return GeminiVerificationPayload(
                approved: decoded.approved,
                confidence: decoded.confidence,
                reason: trimmedReason
            )
        } catch let error as GeminiAPIError {
            throw error
        } catch {
            throw GeminiAPIError.malformedVerificationJSON("Expected JSON object with approved, confidence, and reason.")
        }
    }

    // MARK: - Private Helpers

    private func fetchModels(usingAPIKey apiKey: String) async throws -> [GeminiModelInfo] {
        let endpoint = Self.baseURL.appendingPathComponent("models")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let (data, httpResponse) = try await performRequest(request)
        try validateHTTPStatus(httpResponse, data: data)

        let decoded: GeminiModelsListResponse
        do {
            decoded = try JSONDecoder().decode(GeminiModelsListResponse.self, from: data)
        } catch {
            throw GeminiAPIError.malformedVerificationJSON("Unable to decode Gemini models list.")
        }

        let models = (decoded.models ?? [])
            .filter { $0.supportsGenerateContent && $0.modelID.lowercased().contains("gemini") }
            .sorted { $0.modelID > $1.modelID }

        return models
    }

    private func performRequest(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw GeminiAPIError.networkFailure("Invalid server response.")
            }
            return (data, httpResponse)
        } catch let error as GeminiAPIError {
            throw error
        } catch let urlError as URLError {
            if urlError.code == .timedOut {
                throw GeminiAPIError.timedOut
            }
            throw GeminiAPIError.networkFailure(urlError.localizedDescription)
        } catch {
            throw GeminiAPIError.networkFailure(error.localizedDescription)
        }
    }

    private func validateHTTPStatus(_ response: HTTPURLResponse, data: Data) throws {
        guard (200...299).contains(response.statusCode) else {
            let decodedError = try? JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data)
            let message = decodedError?.error?.message ?? HTTPURLResponse.localizedString(forStatusCode: response.statusCode)
            throw mapAPIError(statusCode: response.statusCode, message: message)
        }
    }

    private func mapAPIError(statusCode: Int, message: String) -> GeminiAPIError {
        switch statusCode {
        case 400 where message.lowercased().contains("api key"):
            return .invalidAPIKey(message)
        case 401, 403:
            return .invalidAPIKey(message)
        case 404:
            return .modelUnavailable(message)
        case 429:
            return .rateLimited(message)
        default:
            return .httpError(statusCode: statusCode, message: message)
        }
    }

    private func sanitizeModelID(_ modelID: String) -> String {
        let trimmed = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("models/") ? String(trimmed.dropFirst("models/".count)) : trimmed
        return stripped.isEmpty ? UserPreferencesStore.defaultModelID : stripped
    }

    private static func stripMarkdownCodeFences(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
