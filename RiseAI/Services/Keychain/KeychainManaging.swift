import Foundation

enum KeychainError: LocalizedError, Equatable, Sendable {
    case invalidData
    case itemNotFound
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidData:
            return L10n.tr("Unable to encode or decode secure credential.")
        case .itemNotFound:
            return L10n.tr("No API key is currently stored.")
        case .unexpectedStatus(let status):
            return L10n.fmt("Keychain operation failed with status code %d.", Int(status))
        }
    }
}

protocol KeychainManaging: Sendable {
    func saveAPIKey(_ apiKey: String, for provider: AIProvider) throws
    func loadAPIKey(for provider: AIProvider) throws -> String?
    func deleteAPIKey(for provider: AIProvider) throws
    func hasAPIKey(for provider: AIProvider) -> Bool

    // Backward-compatible Gemini helpers
    func saveGeminiAPIKey(_ apiKey: String) throws
    func loadGeminiAPIKey() throws -> String?
    func deleteGeminiAPIKey() throws
    func hasGeminiAPIKey() -> Bool
}

extension KeychainManaging {
    func saveGeminiAPIKey(_ apiKey: String) throws {
        try saveAPIKey(apiKey, for: .gemini)
    }

    func loadGeminiAPIKey() throws -> String? {
        try loadAPIKey(for: .gemini)
    }

    func deleteGeminiAPIKey() throws {
        try deleteAPIKey(for: .gemini)
    }

    func hasGeminiAPIKey() -> Bool {
        hasAPIKey(for: .gemini)
    }
}
