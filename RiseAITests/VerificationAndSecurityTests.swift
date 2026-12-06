import Foundation
import SwiftData
import XCTest
@testable import RiseAI

final class VerificationAndSecurityTests: XCTestCase {
    private func makeCapture(bytes: [UInt8] = [0xFF, 0xD8, 0x01, 0x02], sessionID: UUID, capturedAt: Date = Date()) -> LivePhotoCapture {
        let data = Data(bytes)
        return LivePhotoCapture(
            jpegData: data,
            thumbnailData: nil,
            capturedAt: capturedAt,
            sessionID: sessionID,
            sha256Hex: ImageProcessor.sha256Hex(for: data)
        )
    }

    func testApprovedPhotoIssuesCompletionToken() async {
        let client = StubGeminiClient()
        client.verifyResult = .success(
            GeminiVerificationPayload(approved: true, confidence: 0.95, reason: "Clear outdoor blue sky and rooftops.")
        )
        let verifier = PhotoMissionVerifier(geminiClient: client)
        let alarmID = UUID()
        let sessionID = UUID()
        let now = Date()
        let capture = makeCapture(sessionID: sessionID, capturedAt: now)

        let result = await verifier.verify(
            capture: capture,
            alarmID: alarmID,
            mission: MissionConfiguration(type: .outdoorSky, difficulty: .medium),
            modelID: "gemini-2.5-flash",
            sessionID: sessionID,
            sessionStartedAt: now.addingTimeInterval(-10),
            attemptsCount: 1,
            now: now
        )

        XCTAssertTrue(result.outcome.isApproved)
        XCTAssertEqual(result.completionToken?.alarmID, alarmID)
        XCTAssertEqual(result.completionToken?.missionType, .outdoorSky)
    }

    func testLowConfidenceRejectedUnderStrictDifficulty() async {
        let client = StubGeminiClient()
        client.verifyResult = .success(
            GeminiVerificationPayload(approved: true, confidence: 0.80, reason: "Partial sky visible.")
        )
        let verifier = PhotoMissionVerifier(geminiClient: client)
        let sessionID = UUID()
        let now = Date()

        let result = await verifier.verify(
            capture: makeCapture(sessionID: sessionID, capturedAt: now),
            alarmID: UUID(),
            mission: MissionConfiguration(type: .outdoorSky, difficulty: .hard),
            modelID: "gemini-2.5-flash",
            sessionID: sessionID,
            sessionStartedAt: now.addingTimeInterval(-5),
            attemptsCount: 1,
            now: now
        )

        XCTAssertFalse(result.outcome.isApproved)
        XCTAssertNil(result.completionToken)
        if case .rejected = result.outcome {
            // Expected
        } else {
            XCTFail("Expected rejection when confidence is below strict threshold, got \(result.outcome)")
        }
    }

    func testNetworkTimeoutNeverApprovesOrIssuesToken() async {
        let client = StubGeminiClient()
        client.verifyResult = .failure(GeminiAPIError.timedOut)
        let verifier = PhotoMissionVerifier(geminiClient: client)
        let sessionID = UUID()
        let now = Date()

        let result = await verifier.verify(
            capture: makeCapture(sessionID: sessionID, capturedAt: now),
            alarmID: UUID(),
            mission: MissionConfiguration(type: .outdoorSky, difficulty: .easy),
            modelID: "gemini-2.5-flash",
            sessionID: sessionID,
            sessionStartedAt: now.addingTimeInterval(-5),
            attemptsCount: 1,
            now: now
        )

        XCTAssertFalse(result.outcome.isApproved)
        XCTAssertNil(result.completionToken)
        if case .networkError = result.outcome {
            // Expected
        } else {
            XCTFail("Expected networkError outcome, got \(result.outcome)")
        }
    }

    func testAntiReplayBlocksStaleAndDuplicatePhotos() async {
        let client = StubGeminiClient()
        client.verifyResult = .success(
            GeminiVerificationPayload(approved: true, confidence: 0.96, reason: "Outdoor sky.")
        )
        let verifier = PhotoMissionVerifier(geminiClient: client)
        let sessionID = UUID()
        let now = Date()

        // 1. Stale photo (> 45s old) rejected
        let staleCapture = makeCapture(bytes: [0x10, 0x20], sessionID: sessionID, capturedAt: now.addingTimeInterval(-90))
        let staleResult = await verifier.verify(
            capture: staleCapture,
            alarmID: UUID(),
            mission: MissionConfiguration(type: .outdoorSky),
            modelID: "gemini-2.5-flash",
            sessionID: sessionID,
            sessionStartedAt: now.addingTimeInterval(-120),
            attemptsCount: 1,
            now: now
        )
        XCTAssertNil(staleResult.completionToken)
        if case .antiReplayRejected = staleResult.outcome {} else {
            XCTFail("Expected antiReplayRejected for stale photo")
        }

        // 2. Fresh photo succeeds once, then identical duplicate frame is rejected
        let freshCapture = makeCapture(bytes: [0xAA, 0xBB, 0xCC], sessionID: sessionID, capturedAt: now)
        let first = await verifier.verify(
            capture: freshCapture,
            alarmID: UUID(),
            mission: MissionConfiguration(type: .outdoorSky),
            modelID: "gemini-2.5-flash",
            sessionID: sessionID,
            sessionStartedAt: now.addingTimeInterval(-5),
            attemptsCount: 1,
            now: now
        )
        XCTAssertNotNil(first.completionToken)

        let duplicate = await verifier.verify(
            capture: freshCapture,
            alarmID: UUID(),
            mission: MissionConfiguration(type: .outdoorSky),
            modelID: "gemini-2.5-flash",
            sessionID: sessionID,
            sessionStartedAt: now.addingTimeInterval(-5),
            attemptsCount: 2,
            now: now
        )
        XCTAssertNil(duplicate.completionToken)
        if case .antiReplayRejected = duplicate.outcome {} else {
            XCTFail("Expected antiReplayRejected for duplicate photo frame")
        }
    }

    @MainActor
    func testAppStateLaunchAndActiveAlarmDismissalGuard() async throws {
        let suiteName = "com.riseai.tests.prefs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferencesStore(defaults: defaults)
        let keychain = InMemoryKeychainMock(initialKey: nil)
        let coordinator = AlarmCoordinator(notificationScheduler: MockAlarmScheduler())
        let appState = AppState(preferences: prefs, keychain: keychain, geminiClient: StubGeminiClient(), alarmCoordinator: coordinator)

        // Fresh launch opens onboarding and reports Gemini disconnected.
        XCTAssertTrue(appState.isShowingOnboarding)
        XCTAssertFalse(appState.isGeminiConnected)

        let schema = Schema([AlarmItem.self, MissionHistoryRecord.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let store = AlarmStore(modelContext: container.mainContext)
        let alarm = try store.createAlarm(
            hour: 7,
            minute: 0,
            label: "Morning Test",
            repeatDays: [.monday],
            sound: .riseDawn,
            snoozeEnabled: false,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 0,
            missionConfiguration: MissionConfiguration(type: .outdoorSky)
        )

        appState.triggerAlarm(alarm)
        XCTAssertNotNil(appState.activeAlarmSession)

        // Wrong alarm ID token must NOT dismiss the active alarm.
        let wrongToken = MissionCompletionToken(
            alarmID: UUID(),
            missionType: .outdoorSky,
            confidence: 0.99,
            reason: "Forged",
            attemptsCount: 1
        )
        let wrongDismissed = await appState.dismissActiveAlarm(with: wrongToken, modelContext: container.mainContext)
        XCTAssertFalse(wrongDismissed)
        XCTAssertNotNil(appState.activeAlarmSession)

        // Valid matching token dismisses alarm and records history without thumbnail by default.
        let validToken = MissionCompletionToken(
            alarmID: alarm.id,
            missionType: .outdoorSky,
            confidence: 0.95,
            reason: "Visible sky",
            attemptsCount: 1,
            optionalThumbnailData: Data([0x01, 0x02])
        )
        let validDismissed = await appState.dismissActiveAlarm(with: validToken, modelContext: container.mainContext)
        XCTAssertTrue(validDismissed)
        XCTAssertNil(appState.activeAlarmSession)

        let history = try store.fetchHistory()
        XCTAssertEqual(history.count, 1)
        XCTAssertNil(history.first?.thumbnailData, "Thumbnails must not be retained unless user opts in.")
    }
}
