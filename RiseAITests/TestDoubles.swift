import Foundation
@testable import RiseAI

final class InMemoryKeychainMock: KeychainManaging, @unchecked Sendable {
    private let lock = NSLock()
    private var storedKeys: [AIProvider: String] = [:]

    init(initialKey: String? = nil, provider: AIProvider = .gemini) {
        if let initialKey {
            self.storedKeys[provider] = initialKey
        }
    }

    func saveAPIKey(_ apiKey: String, for provider: AIProvider) throws {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw KeychainError.invalidData
        }
        lock.lock()
        defer { lock.unlock() }
        storedKeys[provider] = trimmed
    }

    func loadAPIKey(for provider: AIProvider) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storedKeys[provider]
    }

    func deleteAPIKey(for provider: AIProvider) throws {
        lock.lock()
        defer { lock.unlock() }
        storedKeys.removeValue(forKey: provider)
    }

    func hasAPIKey(for provider: AIProvider) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return storedKeys[provider] != nil
    }
}

final class MockURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    static func makeMockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }
}

final class StubGeminiClient: GeminiClientProtocol, @unchecked Sendable {
    var validateResult: Result<[GeminiModelInfo], Error> = .success([])
    var verifyResult: Result<GeminiVerificationPayload, Error> = .failure(GeminiAPIError.missingAPIKey)

    func validateAPIKey(_ apiKey: String) async throws -> [GeminiModelInfo] {
        try validateResult.get()
    }

    func fetchAvailableModels() async throws -> [GeminiModelInfo] {
        try validateResult.get()
    }

    func verifyMissionPhoto(
        jpegData: Data,
        mission: MissionConfiguration,
        modelID: String,
        captureDate: Date
    ) async throws -> GeminiVerificationPayload {
        try verifyResult.get()
    }
}

final class MockAlarmScheduler: AlarmScheduling, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var scheduledAlarms: [AlarmScheduleDescriptor] = []
    private(set) var cancelledIDs: [UUID] = []

    func currentAuthorizationStatus() async -> AlarmAuthorizationStatus { .authorized }
    func requestAuthorization() async -> AlarmAuthorizationStatus { .authorized }

    func scheduleAlarm(_ alarm: AlarmScheduleDescriptor) async throws {
        lock.lock()
        defer { lock.unlock() }
        scheduledAlarms.append(alarm)
    }

    func scheduleSnooze(for alarm: AlarmScheduleDescriptor, minutes: Int) async throws {}

    func cancelAlarm(id: UUID) async {
        lock.lock()
        defer { lock.unlock() }
        cancelledIDs.append(id)
    }

    func stopActiveAlarm(id: UUID) async {}
}
