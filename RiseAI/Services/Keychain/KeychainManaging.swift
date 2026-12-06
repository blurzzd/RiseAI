import Foundation

enum KeychainError: LocalizedError, Equatable, Sendable {
    case invalidData
    case itemNotFound
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidData:
            return "Unable to encode or decode secure credential."
        case .itemNotFound:
            return "No Gemini API key is currently stored."
        case .unexpectedStatus(let status):
            return "Keychain operation failed with status code \(status)."
        }
    }
}

protocol KeychainManaging: Sendable {
    func saveGeminiAPIKey(_ apiKey: String) throws
    func loadGeminiAPIKey() throws -> String?
    func deleteGeminiAPIKey() throws
    func hasGeminiAPIKey() -> Bool
}
