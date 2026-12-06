import Foundation

protocol AIVerificationClientProtocol: Sendable {
    func validateConnection(
        apiKey: String,
        provider: AIProvider,
        customBaseURL: String
    ) async throws -> [AIModelInfo]

    func fetchAvailableModels(
        for provider: AIProvider,
        customBaseURL: String
    ) async throws -> [AIModelInfo]

    func verifyMissionPhoto(
        jpegData: Data,
        mission: MissionConfiguration,
        configuration: AIProviderConfiguration,
        captureDate: Date
    ) async throws -> GeminiVerificationPayload
}

/// Multi-provider HTTPS AI verification client supporting:
/// - Google Gemini (delegates directly to `GeminiAPIService` to preserve proven v1.0.0 behavior)
/// - OpenAI (`/v1/models` & `/v1/chat/completions`)
/// - Anthropic (`/v1/models` & `/v1/messages`)
/// - DeepSeek (OpenAI-compatible endpoint)
/// - Custom OpenAI-compatible provider (user-configured URL + API key)
/// Never logs API keys or image payloads.
final class MultiProviderAIService: AIVerificationClientProtocol, @unchecked Sendable {
    static let anthropicVersion = "2023-06-01"

    private let session: URLSession
    private let keychain: KeychainManaging
    private let geminiService: GeminiClientProtocol

    init(
        session: URLSession = GeminiAPIService.makeDefaultSession(),
        keychain: KeychainManaging = KeychainService(),
        geminiService: GeminiClientProtocol? = nil
    ) {
        self.session = session
        self.keychain = keychain
        self.geminiService = geminiService ?? GeminiAPIService(session: session, keychain: keychain)
    }

    func validateConnection(
        apiKey: String,
        provider: AIProvider,
        customBaseURL: String = ""
    ) async throws -> [AIModelInfo] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiAPIError.missingAPIKey
        }

        switch provider {
        case .gemini:
            let models = try await geminiService.validateAPIKey(trimmedKey)
            return models.map(AIModelInfo.init(geminiModel:))

        case .anthropic:
            return try await fetchAnthropicModels(apiKey: trimmedKey)

        case .openai, .deepseek, .custom:
            let baseURL = try Self.resolveOpenAICompatibleBaseURL(
                provider: provider,
                customBaseURL: customBaseURL
            )
            return try await fetchOpenAICompatibleModels(
                baseURL: baseURL,
                apiKey: trimmedKey,
                provider: provider
            )
        }
    }

    func fetchAvailableModels(
        for provider: AIProvider,
        customBaseURL: String = ""
    ) async throws -> [AIModelInfo] {
        guard let apiKey = try keychain.loadAPIKey(for: provider), !apiKey.isEmpty else {
            throw GeminiAPIError.missingAPIKey
        }
        return try await validateConnection(
            apiKey: apiKey,
            provider: provider,
            customBaseURL: customBaseURL
        )
    }

    func verifyMissionPhoto(
        jpegData: Data,
        mission: MissionConfiguration,
        configuration: AIProviderConfiguration,
        captureDate: Date = Date()
    ) async throws -> GeminiVerificationPayload {
        switch configuration.provider {
        case .gemini:
            return try await geminiService.verifyMissionPhoto(
                jpegData: jpegData,
                mission: mission,
                modelID: configuration.modelID,
                captureDate: captureDate
            )

        case .anthropic:
            guard let apiKey = try keychain.loadAPIKey(for: .anthropic), !apiKey.isEmpty else {
                throw GeminiAPIError.missingAPIKey
            }
            return try await verifyWithAnthropic(
                jpegData: jpegData,
                mission: mission,
                modelID: configuration.modelID,
                apiKey: apiKey,
                captureDate: captureDate
            )

        case .openai, .deepseek, .custom:
            guard let apiKey = try keychain.loadAPIKey(for: configuration.provider), !apiKey.isEmpty else {
                throw GeminiAPIError.missingAPIKey
            }
            let baseURL = try Self.resolveOpenAICompatibleBaseURL(
                provider: configuration.provider,
                customBaseURL: configuration.customBaseURL
            )
            return try await verifyWithOpenAICompatible(
                baseURL: baseURL,
                jpegData: jpegData,
                mission: mission,
                modelID: configuration.modelID,
                apiKey: apiKey,
                captureDate: captureDate
            )
        }
    }

    // MARK: - URL Normalization

    static func resolveOpenAICompatibleBaseURL(
        provider: AIProvider,
        customBaseURL: String
    ) throws -> URL {
        let raw = (provider == .custom ? customBaseURL : provider.defaultBaseURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !raw.isEmpty else {
            throw GeminiAPIError.networkFailure(L10n.tr("Custom provider URL is required."))
        }

        var normalized = raw
        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        if normalized.hasSuffix("/chat/completions") {
            normalized = String(normalized.dropLast("/chat/completions".count))
        } else if normalized.hasSuffix("/models") {
            normalized = String(normalized.dropLast("/models".count))
        }
        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }

        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = url.host,
              !host.isEmpty else {
            throw GeminiAPIError.networkFailure(L10n.tr("Enter a valid http:// or https:// base URL for your custom provider."))
        }

        return url
    }

    // MARK: - Anthropic Implementation

    private struct AnthropicModelsResponse: Decodable {
        struct ModelEntry: Decodable {
            let id: String
            let display_name: String?
        }
        let data: [ModelEntry]?
    }

    private struct AnthropicMessagesRequest: Encodable {
        struct Message: Encodable {
            let role: String
            let content: [ContentBlock]
        }
        struct ImageSource: Encodable {
            let type: String
            let media_type: String
            let data: String
        }
        struct ContentBlock: Encodable {
            let type: String
            let text: String?
            let source: ImageSource?

            static func text(_ value: String) -> ContentBlock {
                ContentBlock(type: "text", text: value, source: nil)
            }

            static func jpegImage(base64: String) -> ContentBlock {
                ContentBlock(
                    type: "image",
                    text: nil,
                    source: ImageSource(type: "base64", media_type: "image/jpeg", data: base64)
                )
            }
        }

        let model: String
        let max_tokens: Int
        let temperature: Double
        let messages: [Message]
    }

    private struct AnthropicMessagesResponse: Decodable {
        struct ContentBlock: Decodable {
            let type: String?
            let text: String?
        }
        let content: [ContentBlock]?
    }

    private func fetchAnthropicModels(apiKey: String) async throws -> [AIModelInfo] {
        let baseURL = URL(string: AIProvider.anthropic.defaultBaseURL)!
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.httpMethod = "GET"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.anthropicVersion, forHTTPHeaderField: "anthropic-version")

        let (data, httpResponse) = try await performRequest(request)
        try validateHTTPStatus(httpResponse, data: data)

        let decoded = try JSONDecoder().decode(AnthropicModelsResponse.self, from: data)
        return (decoded.data ?? [])
            .map { AIModelInfo(modelID: $0.id, displayName: $0.display_name, provider: .anthropic) }
            .sorted { $0.modelID > $1.modelID }
    }

    private func verifyWithAnthropic(
        jpegData: Data,
        mission: MissionConfiguration,
        modelID: String,
        apiKey: String,
        captureDate: Date
    ) async throws -> GeminiVerificationPayload {
        let baseURL = URL(string: AIProvider.anthropic.defaultBaseURL)!
        var request = URLRequest(url: baseURL.appendingPathComponent("messages"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.anthropicVersion, forHTTPHeaderField: "anthropic-version")

        let prompt = GeminiPromptBuilder.buildPrompt(for: mission, captureDate: captureDate)
        let body = AnthropicMessagesRequest(
            model: modelID.isEmpty ? AIProvider.anthropic.defaultModelID : modelID,
            max_tokens: 512,
            temperature: 0.1,
            messages: [
                .init(
                    role: "user",
                    content: [
                        .jpegImage(base64: jpegData.base64EncodedString()),
                        .text(prompt)
                    ]
                )
            ]
        )

        request.httpBody = try JSONEncoder().encode(body)
        let (data, httpResponse) = try await performRequest(request)
        try validateHTTPStatus(httpResponse, data: data)

        let responseDTO: AnthropicMessagesResponse
        do {
            responseDTO = try JSONDecoder().decode(AnthropicMessagesResponse.self, from: data)
        } catch {
            throw GeminiAPIError.malformedVerificationJSON("Invalid Anthropic response envelope.")
        }

        let rawText = (responseDTO.content ?? [])
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !rawText.isEmpty else {
            throw GeminiAPIError.emptyResponse
        }
        return try GeminiAPIService.parseVerificationPayload(from: rawText)
    }

    // MARK: - OpenAI / DeepSeek / Custom OpenAI-Compatible Implementation

    private struct OpenAIModelsResponse: Decodable {
        struct ModelEntry: Decodable {
            let id: String
        }
        let data: [ModelEntry]?
    }

    private struct OpenAIChatRequest: Encodable {
        struct ResponseFormat: Encodable {
            let type: String
        }
        struct ImageURL: Encodable {
            let url: String
        }
        struct ContentPart: Encodable {
            let type: String
            let text: String?
            let image_url: ImageURL?

            static func text(_ value: String) -> ContentPart {
                ContentPart(type: "text", text: value, image_url: nil)
            }

            static func jpegDataURL(_ base64: String) -> ContentPart {
                ContentPart(
                    type: "image_url",
                    text: nil,
                    image_url: ImageURL(url: "data:image/jpeg;base64,\(base64)")
                )
            }
        }
        struct Message: Encodable {
            let role: String
            let content: [ContentPart]
        }

        let model: String
        let temperature: Double
        let response_format: ResponseFormat
        let messages: [Message]
    }

    private struct OpenAIChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let textContent: String?

                private struct Part: Decodable {
                    let text: String?
                }

                enum CodingKeys: String, CodingKey {
                    case content
                }

                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    if let str = try? container.decode(String.self, forKey: .content) {
                        self.textContent = str
                    } else if let parts = try? container.decode([Part].self, forKey: .content) {
                        self.textContent = parts.compactMap(\.text).joined()
                    } else {
                        self.textContent = nil
                    }
                }
            }
            let message: Message?
        }
        let choices: [Choice]?
    }

    private struct GenericAPIErrorEnvelope: Decodable {
        struct InnerError: Decodable {
            let message: String?
        }
        let error: InnerError?
        let message: String?
    }

    private func fetchOpenAICompatibleModels(
        baseURL: URL,
        apiKey: String,
        provider: AIProvider
    ) async throws -> [AIModelInfo] {
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, httpResponse) = try await performRequest(request)
        try validateHTTPStatus(httpResponse, data: data)

        guard let decoded = try? JSONDecoder().decode(OpenAIModelsResponse.self, from: data) else {
            return provider.fallbackModelOptions.map { AIModelInfo(modelID: $0, provider: provider) }
        }

        var ids = (decoded.data ?? []).map(\.id)
        if provider == .openai {
            ids = ids.filter { id in
                let lower = id.lowercased()
                return (lower.contains("gpt-4") || lower.contains("gpt-5") || lower.hasPrefix("o4") || lower.hasPrefix("o3"))
                    && !lower.contains("audio")
                    && !lower.contains("realtime")
                    && !lower.contains("transcribe")
                    && !lower.contains("tts")
            }
        }

        let uniqueSorted = Array(Set(ids)).sorted(by: >)
        if uniqueSorted.isEmpty {
            return provider.fallbackModelOptions.map { AIModelInfo(modelID: $0, provider: provider) }
        }
        return uniqueSorted.map { AIModelInfo(modelID: $0, provider: provider) }
    }

    private func verifyWithOpenAICompatible(
        baseURL: URL,
        jpegData: Data,
        mission: MissionConfiguration,
        modelID: String,
        apiKey: String,
        captureDate: Date
    ) async throws -> GeminiVerificationPayload {
        var request = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let prompt = GeminiPromptBuilder.buildPrompt(for: mission, captureDate: captureDate)
        let body = OpenAIChatRequest(
            model: modelID,
            temperature: 0.1,
            response_format: .init(type: "json_object"),
            messages: [
                .init(
                    role: "user",
                    content: [
                        .text(prompt),
                        .jpegDataURL(jpegData.base64EncodedString())
                    ]
                )
            ]
        )

        request.httpBody = try JSONEncoder().encode(body)
        let (data, httpResponse) = try await performRequest(request)
        try validateHTTPStatus(httpResponse, data: data)

        let responseDTO: OpenAIChatResponse
        do {
            responseDTO = try JSONDecoder().decode(OpenAIChatResponse.self, from: data)
        } catch {
            throw GeminiAPIError.malformedVerificationJSON("Invalid OpenAI-compatible response envelope.")
        }

        guard let rawText = responseDTO.choices?
            .first?
            .message?
            .textContent?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawText.isEmpty else {
            throw GeminiAPIError.emptyResponse
        }

        return try GeminiAPIService.parseVerificationPayload(from: rawText)
    }

    // MARK: - Networking Helpers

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
            let envelope = try? JSONDecoder().decode(GenericAPIErrorEnvelope.self, from: data)
            let message = envelope?.error?.message
                ?? envelope?.message
                ?? HTTPURLResponse.localizedString(forStatusCode: response.statusCode)

            switch response.statusCode {
            case 401, 403:
                throw GeminiAPIError.invalidAPIKey(message)
            case 404:
                throw GeminiAPIError.modelUnavailable(message)
            case 429:
                throw GeminiAPIError.rateLimited(message)
            default:
                throw GeminiAPIError.httpError(statusCode: response.statusCode, message: message)
            }
        }
    }
}
