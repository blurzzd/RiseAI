import Foundation
import UserNotifications

final class NotificationAlarmScheduler: AlarmScheduling, @unchecked Sendable {
    static let alarmCategoryID = "RISEAI_ALARM_CATEGORY"
    static let openMissionActionID = "RISEAI_OPEN_MISSION"
    static let alarmIDUserInfoKey = "riseai_alarm_id"

    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        registerNotificationCategories()
    }

    func currentAuthorizationStatus() async -> AlarmAuthorizationStatus {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }

    func requestAuthorization() async -> AlarmAuthorizationStatus {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            return granted ? .authorized : .denied
        } catch {
            return .denied
        }
    }

    func scheduleAlarm(_ alarm: AlarmScheduleDescriptor) async throws {
        await cancelAlarm(id: alarm.id)

        let content = makeNotificationContent(for: alarm, isSnooze: false)

        if alarm.repeatDays.isEmpty {
            var components = DateComponents()
            components.hour = alarm.hour
            components.minute = alarm.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: notificationIdentifier(alarmID: alarm.id, weekday: nil),
                content: content,
                trigger: trigger
            )
            try await center.add(request)
        } else {
            for day in alarm.repeatDays.sorted() {
                var components = DateComponents()
                components.weekday = day.rawValue
                components.hour = alarm.hour
                components.minute = alarm.minute
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                let request = UNNotificationRequest(
                    identifier: notificationIdentifier(alarmID: alarm.id, weekday: day),
                    content: content,
                    trigger: trigger
                )
                try await center.add(request)
            }
        }
    }

    func scheduleSnooze(for alarm: AlarmScheduleDescriptor, minutes: Int) async throws {
        let content = makeNotificationContent(for: alarm, isSnooze: true)
        let interval = TimeInterval(max(1, minutes) * 60)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: "riseai.snooze.\(alarm.id.uuidString).\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: trigger
        )
        try await center.add(request)
    }

    func cancelAlarm(id: UUID) async {
        var ids = [notificationIdentifier(alarmID: id, weekday: nil)]
        for day in Weekday.allCases {
            ids.append(notificationIdentifier(alarmID: id, weekday: day))
        }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func stopActiveAlarm(id: UUID) async {
        center.removeDeliveredNotifications(withIdentifiers: [notificationIdentifier(alarmID: id, weekday: nil)])
    }

    private func registerNotificationCategories() {
        let openAction = UNNotificationAction(
            identifier: Self.openMissionActionID,
            title: "Start Wake-Up Mission",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.alarmCategoryID,
            actions: [openAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        center.setNotificationCategories([category])
    }

    private func makeNotificationContent(for alarm: AlarmScheduleDescriptor, isSnooze: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = isSnooze ? "\(alarm.label) — Snooze Over" : alarm.label
        content.subtitle = alarm.missionSummary
        content.body = "Open RiseAI and complete your wake-up mission to dismiss this alarm."
        content.sound = alarm.sound.notificationSound
        content.categoryIdentifier = Self.alarmCategoryID
        content.interruptionLevel = .timeSensitive
        content.relevanceScore = 1.0
        content.userInfo = [Self.alarmIDUserInfoKey: alarm.id.uuidString]
        return content
    }

    private func notificationIdentifier(alarmID: UUID, weekday: Weekday?) -> String {
        if let weekday {
            return "riseai.alarm.\(alarmID.uuidString).day.\(weekday.rawValue)"
        }
        return "riseai.alarm.\(alarmID.uuidString).once"
    }
}
