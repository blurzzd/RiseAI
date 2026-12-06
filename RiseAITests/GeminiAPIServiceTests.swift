import Foundation
import XCTest
@testable import RiseAI

final class GeminiAPIServiceTests: XCTestCase {
    private var keychain: InMemoryKeychainMock!
    private var service: GeminiAPIService!

    override func setUp() {
        super.setUp()
        keychain = InMemoryKeychainMock(initialKey: "test-gemini-key-123")
        service = GeminiAPIService(session: MockURLProtocol.makeMockSession(), keychain: keychain)
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        service = nil
        keychain = nil
        super.tearDown()
    }

    func testConnectivityAndModelListingSucceeds() async throws {
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-gemini-key-123")
            XCTAssertTrue(request.url?.absoluteString.hasSuffix("/v1beta/models") == true)

            let json = """
            {
              "models": [
                {
                  "name": "models/gemini-2.5-flash",
                  "displayName": "Gemini 2.5 Flash",
                  "supportedGenerationMethods": ["generateContent"]
                },
                {
                  "name": "models/embedding-001",
                  "displayName": "Embedding",
                  "supportedGenerationMethods": ["embedContent"]
                }
              ]
            }
            """
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let models = try await service.validateAPIKey("test-gemini-key-123")
        XCTAssertEqual(models.count, 1)
        XCTAssertEqual(models.first?.modelID, "gemini-2.5-flash")
    }

    func testVerifyMissionPhotoApprovalParsing() async throws {
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-gemini-key-123")
            XCTAssertTrue(request.url?.absoluteString.contains("models/gemini-2.5-flash:generateContent") == true)

            let json = """
            {
              "candidates": [
                {
                  "content": {
                    "parts": [
                      {
                        "text": "{\\"approved\\": true, \\"confidence\\": 0.96, \\"reason\\": \\"Visible outdoor morning sky with natural trees and daylight.\\"}"
                      }
                    ]
                  }
                }
              ]
            }
            """
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let payload = try await service.verifyMissionPhoto(
            jpegData: Data([0xFF, 0xD8, 0xFF, 0xD9]),
            mission: MissionConfiguration(type: .outdoorSky, difficulty: .medium),
            modelID: "gemini-2.5-flash"
        )

        XCTAssertTrue(payload.approved)
        XCTAssertEqual(payload.confidence, 0.96, accuracy: 0.001)
        XCTAssertTrue(payload.reason.contains("outdoor morning sky"))
    }

    func testVerifyMissionPhotoRejectionParsing() async throws {
        MockURLProtocol.requestHandler = { request in
            let json = """
            {
              "candidates": [
                {
                  "content": {
                    "parts": [
                      {
                        "text": "```json\\n{\\"approved\\": false, \\"confidence\\": 0.91, \\"reason\\": \\"Image shows a blue computer monitor indoors rather than real sky.\\"}\\n```"
                      }
                    ]
                  }
                }
              ]
            }
            """
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let payload = try await service.verifyMissionPhoto(
            jpegData: Data([0x01, 0x02, 0x03]),
            mission: MissionConfiguration(type: .outdoorSky),
            modelID: "gemini-2.5-flash"
        )

        XCTAssertFalse(payload.approved)
        XCTAssertTrue(payload.reason.contains("computer monitor"))
    }

    func testMalformedJSONThrowsError() throws {
        XCTAssertThrowsError(try GeminiAPIService.parseVerificationPayload(from: "not valid json")) { error in
            guard case GeminiAPIError.malformedVerificationJSON = error else {
                return XCTFail("Expected malformedVerificationJSON, got \(error)")
            }
        }

        XCTAssertThrowsError(try GeminiAPIService.parseVerificationPayload(from: #"{"approved": true, "confidence": 1.5, "reason": "bad range"}"#)) { error in
            guard case GeminiAPIError.malformedVerificationJSON = error else {
                return XCTFail("Expected malformedVerificationJSON for out-of-range confidence, got \(error)")
            }
        }
    }

    func testNetworkTimeoutMapsToTimedOutError() async {
        MockURLProtocol.requestHandler = { _ in
            throw URLError(.timedOut)
        }

        do {
            _ = try await service.verifyMissionPhoto(
                jpegData: Data([0x01]),
                mission: MissionConfiguration(type: .outdoorSky),
                modelID: "gemini-2.5-flash"
            )
            XCTFail("Expected timeout error")
        } catch let error as GeminiAPIError {
            XCTAssertEqual(error, .timedOut)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testInvalidKeyMapsToInvalidAPIKeyError() async {
        MockURLProtocol.requestHandler = { request in
            let body = #"{"error": {"code": 401, "message": "API key not valid."}}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (response, Data(body.utf8))
        }

        do {
            _ = try await service.validateAPIKey("bad-key")
            XCTFail("Expected invalidAPIKey error")
        } catch let error as GeminiAPIError {
            if case .invalidAPIKey = error {
                // Expected
            } else {
                XCTFail("Expected invalidAPIKey, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMissingAPIKeyThrowsMissingAPIKeyError() async {
        let emptyKeychain = InMemoryKeychainMock(initialKey: nil)
        let localService = GeminiAPIService(session: MockURLProtocol.makeMockSession(), keychain: emptyKeychain)

        do {
            _ = try await localService.verifyMissionPhoto(
                jpegData: Data([0x01]),
                mission: MissionConfiguration(type: .outdoorSky),
                modelID: "gemini-2.5-flash"
            )
            XCTFail("Expected missingAPIKey error")
        } catch let error as GeminiAPIError {
            XCTAssertEqual(error, .missingAPIKey)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
