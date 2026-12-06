import Foundation
import SwiftData

struct AlarmStatisticsSnapshot: Equatable, Sendable {
    let currentStreakDays: Int
    let longestStreakDays: Int
    let totalMissionsCompleted: Int
    let averageAttempts: Double
    let averageConfidence: Double
    let missionBreakdown: [MissionType: Int]
}

@MainActor
final class AlarmStore {
    let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func fetchAlarms() throws -> [AlarmItem] {
        let descriptor = FetchDescriptor<AlarmItem>(
            sortBy: [
                SortDescriptor(\.hour, order: .forward),
                SortDescriptor(\.minute, order: .forward),
                SortDescriptor(\.createdAt, order: .forward)
            ]
        )
        return try modelContext.fetch(descriptor)
    }

    func fetchAlarm(by id: UUID) throws -> AlarmItem? {
        let descriptor = FetchDescriptor<AlarmItem>(
            predicate: #Predicate<AlarmItem> { $0.id == id }
        )
        return try modelContext.fetch(descriptor).first
    }

    @discardableResult
    func createAlarm(
        hour: Int,
        minute: Int,
        label: String,
        isEnabled: Bool = true,
        repeatDays: Set<Weekday>,
        sound: AlarmSound,
        snoozeEnabled: Bool,
        snoozeDurationMinutes: Int,
        maxSnoozeCount: Int,
        missionConfiguration: MissionConfiguration
    ) throws -> AlarmItem {
        let item = AlarmItem(
            hour: hour,
            minute: minute,
            label: label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Morning Wake-Up" : label.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: isEnabled,
            repeatDays: repeatDays,
            sound: sound,
            snoozeEnabled: snoozeEnabled,
            snoozeDurationMinutes: snoozeDurationMinutes,
            maxSnoozeCount: maxSnoozeCount,
            missionConfiguration: missionConfiguration
        )
        modelContext.insert(item)
        try modelContext.save()
        return item
    }

    func updateAlarm(
        _ alarm: AlarmItem,
        hour: Int,
        minute: Int,
        label: String,
        isEnabled: Bool,
        repeatDays: Set<Weekday>,
        sound: AlarmSound,
        snoozeEnabled: Bool,
        snoozeDurationMinutes: Int,
        maxSnoozeCount: Int,
        missionConfiguration: MissionConfiguration
    ) throws {
        alarm.hour = max(0, min(23, hour))
        alarm.minute = max(0, min(59, minute))
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        alarm.label = trimmed.isEmpty ? "Morning Wake-Up" : trimmed
        alarm.isEnabled = isEnabled
        alarm.repeatDays = repeatDays
        alarm.sound = sound
        alarm.snoozeEnabled = snoozeEnabled
        alarm.snoozeDurationMinutes = max(1, min(30, snoozeDurationMinutes))
        alarm.maxSnoozeCount = max(0, min(5, maxSnoozeCount))
        alarm.missionConfiguration = missionConfiguration
        alarm.updatedAt = Date()
        try modelContext.save()
    }

    func setEnabled(_ alarm: AlarmItem, isEnabled: Bool) throws {
        alarm.isEnabled = isEnabled
        alarm.updatedAt = Date()
        try modelContext.save()
    }

    func deleteAlarm(_ alarm: AlarmItem) throws {
        modelContext.delete(alarm)
        try modelContext.save()
    }

    func fetchHistory(limit: Int? = nil) throws -> [MissionHistoryRecord] {
        var descriptor = FetchDescriptor<MissionHistoryRecord>(
            sortBy: [SortDescriptor(\.completedAt, order: .reverse)]
        )
        if let limit {
            descriptor.fetchLimit = limit
        }
        return try modelContext.fetch(descriptor)
    }

    @discardableResult
    func recordCompletion(
        alarm: AlarmItem,
        token: MissionCompletionToken,
        durationSeconds: Int,
        retainThumbnail: Bool
    ) throws -> MissionHistoryRecord {
        let record = MissionHistoryRecord(
            alarmID: alarm.id,
            alarmLabel: alarm.label,
            missionType: token.missionType,
            difficulty: alarm.missionConfiguration.difficulty,
            completedAt: token.verifiedAt,
            attemptsCount: token.attemptsCount,
            confidence: token.confidence,
            verificationReason: token.reason,
            durationSeconds: durationSeconds,
            thumbnailData: retainThumbnail ? token.optionalThumbnailData : nil
        )
        modelContext.insert(record)
        try modelContext.save()
        return record
    }

    func clearHistory() throws {
        let records = try fetchHistory()
        for record in records {
            modelContext.delete(record)
        }
        try modelContext.save()
    }

    static func nextScheduledAlarm(
        from alarms: [AlarmItem],
        after referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (alarm: AlarmItem, fireDate: Date)? {
        var best: (alarm: AlarmItem, fireDate: Date)?
        for alarm in alarms where alarm.isEnabled {
            guard let fireDate = alarm.nextFireDate(after: referenceDate, calendar: calendar) else {
                continue
            }
            if let currentBest = best {
                if fireDate < currentBest.fireDate {
                    best = (alarm, fireDate)
                }
            } else {
                best = (alarm, fireDate)
            }
        }
        return best
    }

    static func computeStatistics(
        from records: [MissionHistoryRecord],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> AlarmStatisticsSnapshot {
        guard !records.isEmpty else {
            return AlarmStatisticsSnapshot(
                currentStreakDays: 0,
                longestStreakDays: 0,
                totalMissionsCompleted: 0,
                averageAttempts: 0,
                averageConfidence: 0,
                missionBreakdown: [:]
            )
        }

        let uniqueDays = Set(records.map { calendar.startOfDay(for: $0.completedAt) }).sorted()

        var longest = 0
        var run = 0
        var previousDay: Date?
        for day in uniqueDays {
            if let prev = previousDay,
               let expectedNext = calendar.date(byAdding: .day, value: 1, to: prev),
               calendar.isDate(day, inSameDayAs: expectedNext) {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            previousDay = day
        }

        let today = calendar.startOfDay(for: referenceDate)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var currentStreak = 0
        var cursor: Date?
        if uniqueDays.contains(today) {
            cursor = today
        } else if uniqueDays.contains(yesterday) {
            cursor = yesterday
        }
        while let day = cursor, uniqueDays.contains(day) {
            currentStreak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: day)
        }

        let totalAttempts = records.reduce(0) { $0 + $1.attemptsCount }
        let totalConfidence = records.reduce(0.0) { $0 + $1.confidence }
        var breakdown: [MissionType: Int] = [:]
        for record in records {
            breakdown[record.missionType, default: 0] += 1
        }

        return AlarmStatisticsSnapshot(
            currentStreakDays: currentStreak,
            longestStreakDays: longest,
            totalMissionsCompleted: records.count,
            averageAttempts: Double(totalAttempts) / Double(records.count),
            averageConfidence: totalConfidence / Double(records.count),
            missionBreakdown: breakdown
        )
    }
}
