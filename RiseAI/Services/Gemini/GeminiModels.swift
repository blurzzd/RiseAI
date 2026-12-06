import Foundation

struct GeminiModelInfo: Codable, Identifiable, Equatable, Hashable, Sendable {
    let name: String
    let displayName: String?
    let description: String?
    let supportedGenerationMethods: [String]?

    var id: String { modelID }

    var modelID: String {
        if name.hasPrefix("models/") {
            return String(name.dropFirst("models/".count))
        }
        return name
    }

    var readableName: String {
        if let displayName, !displayName.isEmpty {
            return displayName
        }
        return modelID
    }

    var supportsGenerateContent: Bool {
        supportedGenerationMethods?.contains("generateContent") ?? false
    }
}

struct GeminiModelsListResponse: Codable, Sendable {
    let models: [GeminiModelInfo]?
}

struct GeminiVerificationPayload: Codable, Equatable, Sendable {
    let approved: Bool
    let confidence: Double
    let reason: String
}

struct GeminiGenerateContentRequest: Encodable, Sendable {
    struct Content: Encodable, Sendable {
        let role: String
        let parts: [Part]
    }

    struct InlineData: Encodable, Sendable {
        let mimeType: String
        let data: String

        enum CodingKeys: String, CodingKey {
            case mimeType = "mime_type"
            case data
        }
    }

    struct Part: Encodable, Sendable {
        let text: String?
        let inlineData: InlineData?

        enum CodingKeys: String, CodingKey {
            case text
            case inlineData = "inline_data"
        }

        static func textPart(_ value: String) -> Part {
            Part(text: value, inlineData: nil)
        }

        static func imagePart(mimeType: String = "image/jpeg", base64Data: String) -> Part {
            Part(text: nil, inlineData: InlineData(mimeType: mimeType, data: base64Data))
        }
    }

    struct GenerationConfig: Encodable, Sendable {
        let temperature: Double
        let responseMimeType: String
        let responseSchema: ResponseSchema
    }

    struct ResponseSchema: Encodable, Sendable {
        struct PropertySchema: Encodable, Sendable {
            let type: String
            let description: String
        }

        let type: String
        let properties: [String: PropertySchema]
        let required: [String]
    }

    let contents: [Content]
    let generationConfig: GenerationConfig
}

struct GeminiGenerateContentResponse: Decodable, Sendable {
    struct Candidate: Decodable, Sendable {
        struct Content: Decodable, Sendable {
            struct Part: Decodable, Sendable {
                let text: String?
            }
            let parts: [Part]?
        }
        let content: Content?
        let finishReason: String?
    }

    struct APIErrorBody: Decodable, Sendable {
        let code: Int?
        let message: String?
        let status: String?
    }

    let candidates: [Candidate]?
    let error: APIErrorBody?
}

enum GeminiAPIError: LocalizedError, Equatable, Sendable {
    case missingAPIKey
    case invalidAPIKey(String)
    case rateLimited(String)
    case modelUnavailable(String)
    case networkFailure(String)
    case timedOut
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case malformedVerificationJSON(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No Gemini API key is configured. Add your API key in Settings."
        case .invalidAPIKey(let msg):
            return "Invalid Gemini API key: \(msg)"
        case .rateLimited(let msg):
            return "Gemini API rate limit reached: \(msg)"
        case .modelUnavailable(let msg):
            return "Selected Gemini model is unavailable: \(msg)"
        case .networkFailure(let msg):
            return "Network error while contacting Gemini: \(msg)"
        case .timedOut:
            return "The request to Gemini timed out. Check your connection and try again."
        case .httpError(let code, let msg):
            return "Gemini API returned HTTP \(code): \(msg)"
        case .emptyResponse:
            return "Gemini returned an empty verification response."
        case .malformedVerificationJSON(let msg):
            return "Could not parse Gemini's structured verification output: \(msg)"
        }
    }
}
