import Foundation
import SwiftData
import XCTest
@testable import RiseAI

final class AlarmStoreTests: XCTestCase {
    @MainActor
    private func makeInMemoryStore() throws -> (ModelContainer, AlarmStore) {
        let schema = Schema([AlarmItem.self, MissionHistoryRecord.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let store = AlarmStore(modelContext: container.mainContext)
        return (container, store)
    }

    @MainActor
    func testAlarmCreationAndPersistence() throws {
        let (container, store) = try makeInMemoryStore()
        defer { _ = container }
        let mission = MissionConfiguration(type: .outdoorSky, difficulty: .hard)
        let created = try store.createAlarm(
            hour: 6,
            minute: 45,
            label: "Sunrise Run",
            isEnabled: true,
            repeatDays: [.monday, .wednesday, .friday],
            sound: .solarPulse,
            snoozeEnabled: true,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 1,
            missionConfiguration: mission
        )

        let fetched = try store.fetchAlarms()
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.id, created.id)
        XCTAssertEqual(fetched.first?.hour, 6)
        XCTAssertEqual(fetched.first?.minute, 45)
        XCTAssertEqual(fetched.first?.label, "Sunrise Run")
        XCTAssertEqual(fetched.first?.sound, .solarPulse)
        XCTAssertEqual(fetched.first?.repeatDays, [.monday, .wednesday, .friday])
        XCTAssertEqual(fetched.first?.missionConfiguration.type, .outdoorSky)
        XCTAssertEqual(fetched.first?.missionConfiguration.difficulty, .hard)
    }

    @MainActor
    func testAlarmEditingPersistsChanges() throws {
        let (container, store) = try makeInMemoryStore()
        defer { _ = container }
        let alarm = try store.createAlarm(
            hour: 7,
            minute: 0,
            label: "Work",
            repeatDays: [.monday],
            sound: .riseDawn,
            snoozeEnabled: true,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 2,
            missionConfiguration: MissionConfiguration(type: .outdoorSky, difficulty: .medium)
        )

        let updatedMission = MissionConfiguration(
            type: .anotherRoomObject,
            difficulty: .hard,
            targetObject: "Kettle",
            targetRoom: "Kitchen"
        )

        try store.updateAlarm(
            alarm,
            hour: 8,
            minute: 15,
            label: "Weekend Coffee",
            isEnabled: false,
            repeatDays: [.saturday, .sunday],
            sound: .horizonChime,
            snoozeEnabled: false,
            snoozeDurationMinutes: 10,
            maxSnoozeCount: 0,
            missionConfiguration: updatedMission
        )

        let reloaded = try store.fetchAlarm(by: alarm.id)
        XCTAssertNotNil(reloaded)
        XCTAssertEqual(reloaded?.hour, 8)
        XCTAssertEqual(reloaded?.minute, 15)
        XCTAssertEqual(reloaded?.label, "Weekend Coffee")
        XCTAssertEqual(reloaded?.isEnabled, false)
        XCTAssertEqual(reloaded?.repeatSummary, "Weekends")
        XCTAssertEqual(reloaded?.sound, .horizonChime)
        XCTAssertEqual(reloaded?.snoozeEnabled, false)
        XCTAssertEqual(reloaded?.missionConfiguration.type, .anotherRoomObject)
        XCTAssertEqual(reloaded?.missionConfiguration.targetRoom, "Kitchen")
        XCTAssertEqual(reloaded?.missionConfiguration.targetObject, "Kettle")
    }

    @MainActor
    func testAlarmDeletion() throws {
        let (container, store) = try makeInMemoryStore()
        defer { _ = container }
        let alarm = try store.createAlarm(
            hour: 7,
            minute: 30,
            label: "Temporary",
            repeatDays: [],
            sound: .urgentBeacon,
            snoozeEnabled: false,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 0,
            missionConfiguration: MissionConfiguration()
        )
        XCTAssertEqual(try store.fetchAlarms().count, 1)

        try store.deleteAlarm(alarm)
        XCTAssertTrue(try store.fetchAlarms().isEmpty)
    }

    @MainActor
    func testNextScheduledAlarmChoosesEarliestEnabledAlarm() throws {
        let (container, store) = try makeInMemoryStore()
        defer { _ = container }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        // Reference: Monday 06:00 UTC
        let reference = calendar.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 6, minute: 0))!

        _ = try store.createAlarm(
            hour: 6,
            minute: 30,
            label: "Disabled Earlier",
            isEnabled: false,
            repeatDays: [],
            sound: .riseDawn,
            snoozeEnabled: true,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 1,
            missionConfiguration: MissionConfiguration()
        )
        let target = try store.createAlarm(
            hour: 7,
            minute: 0,
            label: "Target Morning",
            isEnabled: true,
            repeatDays: [],
            sound: .riseDawn,
            snoozeEnabled: true,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 1,
            missionConfiguration: MissionConfiguration()
        )
        _ = try store.createAlarm(
            hour: 8,
            minute: 0,
            label: "Later Morning",
            isEnabled: true,
            repeatDays: [],
            sound: .riseDawn,
            snoozeEnabled: true,
            snoozeDurationMinutes: 5,
            maxSnoozeCount: 1,
            missionConfiguration: MissionConfiguration()
        )

        let alarms = try store.fetchAlarms()
        let next = AlarmStore.nextScheduledAlarm(from: alarms, after: reference, calendar: calendar)
        XCTAssertEqual(next?.alarm.id, target.id)
    }

    @MainActor
    func testStreakAndStatisticsComputation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let day3 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 7, minute: 5))!
        let day2 = calendar.date(byAdding: .day, value: -1, to: day3)!
        let day1 = calendar.date(byAdding: .day, value: -2, to: day3)!

        let records = [
            MissionHistoryRecord(alarmID: UUID(), alarmLabel: "A", missionType: .outdoorSky, difficulty: .medium, completedAt: day1, attemptsCount: 1, confidence: 0.92, verificationReason: "Clear sky"),
            MissionHistoryRecord(alarmID: UUID(), alarmLabel: "A", missionType: .outdoorSky, difficulty: .medium, completedAt: day2, attemptsCount: 2, confidence: 0.88, verificationReason: "Morning clouds"),
            MissionHistoryRecord(alarmID: UUID(), alarmLabel: "B", missionType: .physicalActivity, difficulty: .hard, completedAt: day3, attemptsCount: 1, confidence: 1.0, verificationReason: "Completed squats")
        ]

        let snapshot = AlarmStore.computeStatistics(from: records, referenceDate: day3, calendar: calendar)
        XCTAssertEqual(snapshot.currentStreakDays, 3)
        XCTAssertEqual(snapshot.longestStreakDays, 3)
        XCTAssertEqual(snapshot.totalMissionsCompleted, 3)
        XCTAssertEqual(snapshot.missionBreakdown[.outdoorSky], 2)
        XCTAssertEqual(snapshot.missionBreakdown[.physicalActivity], 1)
    }
}
