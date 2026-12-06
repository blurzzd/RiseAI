import Foundation
import SwiftUI

#if canImport(AlarmKit)
import AlarmKit

@available(iOS 26.0, *)
struct RiseAlarmMetadata: AlarmMetadata {
    let alarmLabel: String
    let missionSummary: String
}

@available(iOS 26.0, *)
final class AlarmKitScheduler: AlarmScheduling, @unchecked Sendable {
    func currentAuthorizationStatus() async -> AlarmAuthorizationStatus {
        switch AlarmManager.shared.authorizationState {
        case .authorized:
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
            let state = try await AlarmManager.shared.requestAuthorization()
            switch state {
            case .authorized:
                return .authorized
            case .denied:
                return .denied
            case .notDetermined:
                return .notDetermined
            @unknown default:
                return .denied
            }
        } catch {
            return .denied
        }
    }

    func scheduleAlarm(_ alarm: AlarmScheduleDescriptor) async throws {
        // Cancel existing registration before rescheduling with updated time/days.
        try? AlarmManager.shared.cancel(id: alarm.id)

        let relativeTime = Alarm.Schedule.Relative.Time(hour: alarm.hour, minute: alarm.minute)
        let recurrence: Alarm.Schedule.Relative.Recurrence
        if alarm.repeatDays.isEmpty {
            recurrence = .never
        } else {
            let weekdays = alarm.repeatDays.sorted().map(\.localeWeekday)
            recurrence = .weekly(weekdays)
        }

        let relativeSchedule = Alarm.Schedule.Relative(time: relativeTime, repeats: recurrence)
        let schedule = Alarm.Schedule.relative(relativeSchedule)

        let stopButton = AlarmButton(
            text: LocalizedStringResource(stringLiteral: "Start Mission"),
            textColor: .white,
            systemImageName: "sun.max.fill"
        )
        let alertPresentation = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: alarm.label),
            stopButton: stopButton
        )
        let presentation = AlarmPresentation(alert: alertPresentation)
        let metadata = RiseAlarmMetadata(
            alarmLabel: alarm.label,
            missionSummary: alarm.missionSummary
        )
        let attributes = AlarmAttributes<RiseAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: Color.orange
        )

        let configuration = AlarmManager.AlarmConfiguration<RiseAlarmMetadata>.alarm(
            schedule: schedule,
            attributes: attributes,
            sound: .default
        )

        _ = try await AlarmManager.shared.schedule(id: alarm.id, configuration: configuration)
    }

    func scheduleSnooze(for alarm: AlarmScheduleDescriptor, minutes: Int) async throws {
        let snoozeID = UUID()
        let fireDate = Date().addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        let schedule = Alarm.Schedule.fixed(fireDate)

        let stopButton = AlarmButton(
            text: LocalizedStringResource(stringLiteral: "Start Mission"),
            textColor: .white,
            systemImageName: "sun.max.fill"
        )
        let alertPresentation = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: "\(alarm.label) (Snoozed)"),
            stopButton: stopButton
        )
        let presentation = AlarmPresentation(alert: alertPresentation)
        let metadata = RiseAlarmMetadata(
            alarmLabel: alarm.label,
            missionSummary: alarm.missionSummary
        )
        let attributes = AlarmAttributes<RiseAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: Color.orange
        )

        let configuration = AlarmManager.AlarmConfiguration<RiseAlarmMetadata>.alarm(
            schedule: schedule,
            attributes: attributes,
            sound: .default
        )

        _ = try await AlarmManager.shared.schedule(id: snoozeID, configuration: configuration)
    }

    func cancelAlarm(id: UUID) async {
        try? AlarmManager.shared.cancel(id: id)
    }

    func stopActiveAlarm(id: UUID) async {
        try? AlarmManager.shared.stop(id: id)
    }
}
#endif
