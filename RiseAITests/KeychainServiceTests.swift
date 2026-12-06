import Foundation
import Security
import XCTest
@testable import RiseAI

final class KeychainServiceTests: XCTestCase {
    func testInMemoryKeychainLifecycle() throws {
        let store = InMemoryKeychainMock()
        XCTAssertFalse(store.hasGeminiAPIKey())
        XCTAssertNil(try store.loadGeminiAPIKey())

        try store.saveGeminiAPIKey("  AIzaSyTestKey12345  ")
        XCTAssertTrue(store.hasGeminiAPIKey())
        XCTAssertEqual(try store.loadGeminiAPIKey(), "AIzaSyTestKey12345")

        try store.saveGeminiAPIKey("AIzaSyUpdatedKey67890")
        XCTAssertEqual(try store.loadGeminiAPIKey(), "AIzaSyUpdatedKey67890")

        try store.deleteGeminiAPIKey()
        XCTAssertFalse(store.hasGeminiAPIKey())
        XCTAssertNil(try store.loadGeminiAPIKey())
    }

    func testEmptyAPIKeyRejected() {
        let store = KeychainService(service: "com.riseai.tests.\(UUID().uuidString)")
        XCTAssertThrowsError(try store.saveGeminiAPIKey("   ")) { error in
            XCTAssertEqual(error as? KeychainError, .invalidData)
        }
    }

    func testKeychainServiceQueryAndRoundTripWhenEntitled() throws {
        let serviceName = "com.riseai.tests.keychain.\(UUID().uuidString)"
        let keychain = KeychainService(service: serviceName)

        let query = keychain.makeBaseQuery()
        XCTAssertEqual(query[kSecClass as String] as? String, kSecClassGenericPassword as String)
        XCTAssertEqual(query[kSecAttrService as String] as? String, serviceName)
        XCTAssertEqual(query[kSecAttrAccount as String] as? String, KeychainService.geminiKeyAccount)

        defer { try? keychain.deleteGeminiAPIKey() }

        do {
            try keychain.saveGeminiAPIKey("AIzaSyKeychainRoundTripTest")
            XCTAssertTrue(keychain.hasGeminiAPIKey())
            XCTAssertEqual(try keychain.loadGeminiAPIKey(), "AIzaSyKeychainRoundTripTest")

            try keychain.saveGeminiAPIKey("AIzaSyKeychainUpdatedValue")
            XCTAssertEqual(try keychain.loadGeminiAPIKey(), "AIzaSyKeychainUpdatedValue")

            try keychain.deleteGeminiAPIKey()
            XCTAssertNil(try keychain.loadGeminiAPIKey())
        } catch KeychainError.unexpectedStatus(let status) where status == errSecMissingEntitlement {
            // Unsigned iOS Simulator test hosts do not carry a keychain-access-groups entitlement.
            XCTAssertEqual(status, errSecMissingEntitlement)
        }
    }
}
