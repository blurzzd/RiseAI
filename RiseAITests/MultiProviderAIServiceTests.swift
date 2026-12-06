import Foundation
import XCTest
@testable import RiseAI

final class MultiProviderAIServiceTests: XCTestCase {
    private var keychain: InMemoryKeychainMock!
    private var service: MultiProviderAIService!

    override func setUp() {
        super.setUp()
        keychain = InMemoryKeychainMock()
        service = MultiProviderAIService(
            session: MockURLProtocol.makeMockSession(),
            keychain: keychain
        )
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        service = nil
        keychain = nil
        super.tearDown()
    }

    func testPerProviderKeychainIsolation() throws {
        try keychain.saveAPIKey("AIza-gemini", for: .gemini)
        try keychain.saveAPIKey("sk-openai", for: .openai)
        try keychain.saveAPIKey("sk-ant-claude", for: .anthropic)
        try keychain.saveAPIKey("sk-deepseek", for: .deepseek)
        try keychain.saveAPIKey("sk-custom", for: .custom)

        XCTAssertEqual(try keychain.loadAPIKey(for: .gemini), "AIza-gemini")
        XCTAssertEqual(try keychain.loadAPIKey(for: .openai), "sk-openai")
        XCTAssertEqual(try keychain.loadAPIKey(for: .anthropic), "sk-ant-claude")
        XCTAssertEqual(try keychain.loadAPIKey(for: .deepseek), "sk-deepseek")
        XCTAssertEqual(try keychain.loadAPIKey(for: .custom), "sk-custom")

        try keychain.deleteAPIKey(for: .openai)
        XCTAssertFalse(keychain.hasAPIKey(for: .openai))
        XCTAssertTrue(keychain.hasAPIKey(for: .gemini))
        XCTAssertTrue(keychain.hasAPIKey(for: .anthropic))
        XCTAssertTrue(keychain.hasAPIKey(for: .deepseek))
        XCTAssertTrue(keychain.hasAPIKey(for: .custom))
    }

    func testCustomBaseURLNormalization() throws {
        let trailingSlash = try MultiProviderAIService.resolveOpenAICompatibleBaseURL(
            provider: .custom,
            customBaseURL: "https://openrouter.ai/api/v1/"
        )
        XCTAssertEqual(trailingSlash.absoluteString, "https://openrouter.ai/api/v1")

        let fullChatEndpoint = try MultiProviderAIService.resolveOpenAICompatibleBaseURL(
            provider: .custom,
            customBaseURL: "https://api.example.com/v1/chat/completions"
        )
        XCTAssertEqual(fullChatEndpoint.absoluteString, "https://api.example.com/v1")

        let modelsEndpoint = try MultiProviderAIService.resolveOpenAICompatibleBaseURL(
            provider: .custom,
            customBaseURL: "http://192.168.1.25:11434/v1/models"
        )
        XCTAssertEqual(modelsEndpoint.absoluteString, "http://192.168.1.25:11434/v1")

        XCTAssertThrowsError(try MultiProviderAIService.resolveOpenAICompatibleBaseURL(provider: .custom, customBaseURL: ""))
        XCTAssertThrowsError(try MultiProviderAIService.resolveOpenAICompatibleBaseURL(provider: .custom, customBaseURL: "ftp://invalid.example.com"))
    }

    func testOpenAIValidationAndImageVerification() async throws {
        try keychain.saveAPIKey("sk-test-openai", for: .openai)

        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test-openai")
            let urlStr = request.url?.absoluteString ?? ""

            if request.httpMethod == "GET" && urlStr.hasSuffix("/v1/models") {
                let json = """
                {
                  "data": [
                    { "id": "gpt-4o-mini" },
                    { "id": "gpt-4.1" },
                    { "id": "gpt-4o-realtime-preview" }
                  ]
                }
                """
                let resp = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (resp, Data(json.utf8))
            }

            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertTrue(urlStr.hasSuffix("/v1/chat/completions"))
            let json = """
            {
              "choices": [
                {
                  "message": {
                    "content": "{\\"approved\\": true, \\"confidence\\": 0.94, \\"reason\\": \\"Clear daylight sky and exterior treeline.\\"}"
                  }
                }
              ]
            }
            """
            let resp = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (resp, Data(json.utf8))
        }

        let models = try await service.validateConnection(apiKey: "sk-test-openai", provider: .openai)
        XCTAssertTrue(models.contains(where: { $0.modelID == "gpt-4o-mini" }))
        XCTAssertFalse(models.contains(where: { $0.modelID.contains("realtime") }))

        let payload = try await service.verifyMissionPhoto(
            jpegData: Data([0xFF, 0xD8, 0x01, 0xD9]),
            mission: MissionConfiguration(type: .outdoorSky, difficulty: .medium),
            configuration: AIProviderConfiguration(provider: .openai, modelID: "gpt-4o-mini")
        )
        XCTAssertTrue(payload.approved)
        XCTAssertEqual(payload.confidence, 0.94, accuracy: 0.001)
    }

    func testAnthropicValidationAndImageVerification() async throws {
        try keychain.saveAPIKey("sk-ant-test", for: .anthropic)

        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant-test")
            XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), MultiProviderAIService.anthropicVersion)
            let urlStr = request.url?.absoluteString ?? ""

            if request.httpMethod == "GET" && urlStr.hasSuffix("/v1/models") {
                let json = """
                {
                  "data": [
                    { "id": "claude-sonnet-4-20250514", "display_name": "Claude Sonnet 4" }
                  ]
                }
                """
                let resp = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (resp, Data(json.utf8))
            }

            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertTrue(urlStr.hasSuffix("/v1/messages"))
            let json = """
            {
              "content": [
                {
                  "type": "text",
                  "text": "{\\"approved\\": true, \\"confidence\\": 0.92, \\"reason\\": \\"Real ceramic coffee mug on a kitchen counter.\\"}"
                }
              ]
            }
            """
            let resp = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (resp, Data(json.utf8))
        }

        let models = try await service.validateConnection(apiKey: "sk-ant-test", provider: .anthropic)
        XCTAssertEqual(models.first?.modelID, "claude-sonnet-4-20250514")

        let payload = try await service.verifyMissionPhoto(
            jpegData: Data([0xFF, 0xD8, 0x02, 0xD9]),
            mission: MissionConfiguration(type: .householdObject, targetObject: "Coffee Mug"),
            configuration: AIProviderConfiguration(provider: .anthropic, modelID: "claude-sonnet-4-20250514")
        )
        XCTAssertTrue(payload.approved)
        XCTAssertTrue(payload.reason.contains("coffee mug"))
    }

    func testDeepSeekAndCustomProviderVerification() async throws {
        try keychain.saveAPIKey("sk-deepseek-test", for: .deepseek)
        try keychain.saveAPIKey("sk-custom-test", for: .custom)

        MockURLProtocol.requestHandler = { request in
            let urlStr = request.url?.absoluteString ?? ""
            if urlStr.contains("api.deepseek.com") {
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-deepseek-test")
                let json = """
                {
                  "choices": [
                    { "message": { "content": "{\\"approved\\": false, \\"confidence\\": 0.88, \\"reason\\": \\"Indoor ceiling light, no outdoor sky visible.\\"}" } }
                  ]
                }
                """
                return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            } else {
                XCTAssertTrue(urlStr.hasPrefix("https://custom-ai.example.org/v1/chat/completions"))
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-custom-test")
                let json = """
                {
                  "choices": [
                    { "message": { "content": "{\\"approved\\": true, \\"confidence\\": 0.91, \\"reason\\": \\"Verified outdoor scene from custom endpoint.\\"}" } }
                  ]
                }
                """
                return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            }
        }

        let deepSeekPayload = try await service.verifyMissionPhoto(
            jpegData: Data([0x01, 0x02]),
            mission: MissionConfiguration(type: .outdoorSky),
            configuration: AIProviderConfiguration(provider: .deepseek, modelID: "deepseek-chat")
        )
        XCTAssertFalse(deepSeekPayload.approved)

        let customPayload = try await service.verifyMissionPhoto(
            jpegData: Data([0x03, 0x04]),
            mission: MissionConfiguration(type: .outdoorScene),
            configuration: AIProviderConfiguration(
                provider: .custom,
                modelID: "qwen2.5-vl-72b-instruct",
                customBaseURL: "https://custom-ai.example.org/v1/"
            )
        )
        XCTAssertTrue(customPayload.approved)
        XCTAssertEqual(customPayload.confidence, 0.91, accuracy: 0.001)
    }

    func testPreferencesPersistSelectedProviderAndCustomURL() {
        let suiteName = "com.riseai.tests.multiprovider.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferencesStore(defaults: defaults)
        XCTAssertEqual(prefs.selectedAIProvider, .gemini)

        prefs.selectedAIProvider = .custom
        prefs.customProviderBaseURL = "https://openrouter.ai/api/v1"
        prefs.setSelectedModel("google/gemini-2.5-flash", for: .custom)

        let reloaded = UserPreferencesStore(defaults: defaults)
        XCTAssertEqual(reloaded.selectedAIProvider, .custom)
        XCTAssertEqual(reloaded.customProviderBaseURL, "https://openrouter.ai/api/v1")
        XCTAssertEqual(reloaded.activeModelID, "google/gemini-2.5-flash")
        XCTAssertEqual(reloaded.activeAIConfiguration.effectiveBaseURL, "https://openrouter.ai/api/v1")
    }
}
