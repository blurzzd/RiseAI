import Foundation
import Security

/// Stores user-supplied AI provider API keys exclusively in the iOS Keychain using
/// `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. Never logs key values.
final class KeychainService: KeychainManaging, @unchecked Sendable {
    static let defaultService = "com.riseai.wakeup.keychain"
    static let geminiKeyAccount = "gemini_api_key"

    let service: String
    let account: String

    init(service: String = KeychainService.defaultService, account: String = KeychainService.geminiKeyAccount) {
        self.service = service
        self.account = account
    }

    func saveAPIKey(_ apiKey: String, for provider: AIProvider) throws {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            throw KeychainError.invalidData
        }

        let baseQuery = makeBaseQuery(for: provider)
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(addStatus)
            }
            return
        }

        throw KeychainError.unexpectedStatus(updateStatus)
    }

    func loadAPIKey(for provider: AIProvider) throws -> String? {
        var query = makeBaseQuery(for: provider)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        switch status {
        case errSecSuccess:
            guard let data = result as? Data,
                  let key = String(data: data, encoding: .utf8),
                  !key.isEmpty else {
                throw KeychainError.invalidData
            }
            return key
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func deleteAPIKey(for provider: AIProvider) throws {
        let query = makeBaseQuery(for: provider)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func hasAPIKey(for provider: AIProvider) -> Bool {
        (try? loadAPIKey(for: provider)) != nil
    }

    func makeBaseQuery() -> [String: Any] {
        makeBaseQuery(for: .gemini)
    }

    func makeBaseQuery(for provider: AIProvider) -> [String: Any] {
        let resolvedAccount = (provider == .gemini) ? account : provider.keychainAccount
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: resolvedAccount
        ]
    }
}
