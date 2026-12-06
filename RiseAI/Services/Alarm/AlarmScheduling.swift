import Foundation

enum AlarmEngineMode: String, Equatable, Sendable {
    case alarmKit
    case localNotificationsFallback

    var title: String {
        switch self {
        case .alarmKit:
            return L10n.tr("Apple AlarmKit (Native)")
        case .localNotificationsFallback:
            return L10n.tr("Local Notifications Fallback")
        }
    }

    var limitationSummary: String {
        switch self {
        case .alarmKit:
            return L10n.tr("Uses iOS 26+ AlarmKit to present high-priority system alarms that can alert reliably through Focus and Silent modes. Completing your RiseAI mission inside the app verifies your wake-up and logs your streak.")
        case .localNotificationsFallback:
            return L10n.tr("Running on iOS 17–25 or an unsigned/sideloaded build without the AlarmKit entitlement. Scheduled alerts use Time-Sensitive local notifications (30-second sound limit per alert; muted if Silent Mode or Focus blocks notifications). Keep notifications enabled and open RiseAI to sound the continuous alarm until your mission is verified.")
        }
    }
}

enum AlarmAuthorizationStatus: String, Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

struct AlarmScheduleDescriptor: Equatable, Sendable {
    let id: UUID
    let hour: Int
    let minute: Int
    let label: String
    let repeatDays: Set<Weekday>
    let sound: AlarmSound
    let missionSummary: String
    let snoozeDurationMinutes: Int

    init(from alarm: AlarmItem) {
        self.id = alarm.id
        self.hour = alarm.hour
        self.minute = alarm.minute
        self.label = alarm.label.isEmpty ? "RiseAI Alarm" : alarm.label
        self.repeatDays = alarm.repeatDays
        self.sound = alarm.sound
        self.missionSummary = alarm.missionConfiguration.summaryText
        self.snoozeDurationMinutes = alarm.snoozeDurationMinutes
    }

    init(
        id: UUID,
        hour: Int,
        minute: Int,
        label: String,
        repeatDays: Set<Weekday>,
        sound: AlarmSound,
        missionSummary: String,
        snoozeDurationMinutes: Int
    ) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.label = label
        self.repeatDays = repeatDays
        self.sound = sound
        self.missionSummary = missionSummary
        self.snoozeDurationMinutes = snoozeDurationMinutes
    }
}

protocol AlarmScheduling: Sendable {
    func currentAuthorizationStatus() async -> AlarmAuthorizationStatus
    func requestAuthorization() async -> AlarmAuthorizationStatus
    func scheduleAlarm(_ alarm: AlarmScheduleDescriptor) async throws
    func scheduleSnooze(for alarm: AlarmScheduleDescriptor, minutes: Int) async throws
    func cancelAlarm(id: UUID) async
    func stopActiveAlarm(id: UUID) async
}
