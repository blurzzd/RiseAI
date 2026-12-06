import Foundation
import SwiftData

enum Weekday: Int, CaseIterable, Codable, Identifiable, Comparable, Sendable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7

    var id: Int { rawValue }

    var shortLabel: String {
        switch self {
        case .sunday: return L10n.tr("Sun")
        case .monday: return L10n.tr("Mon")
        case .tuesday: return L10n.tr("Tue")
        case .wednesday: return L10n.tr("Wed")
        case .thursday: return L10n.tr("Thu")
        case .friday: return L10n.tr("Fri")
        case .saturday: return L10n.tr("Sat")
        }
    }

    var initial: String {
        switch self {
        case .sunday: return "S"
        case .monday: return "M"
        case .tuesday: return "T"
        case .wednesday: return "W"
        case .thursday: return "T"
        case .friday: return "F"
        case .saturday: return "S"
        }
    }

    var localeWeekday: Locale.Weekday {
        switch self {
        case .sunday: return .sunday
        case .monday: return .monday
        case .tuesday: return .tuesday
        case .wednesday: return .wednesday
        case .thursday: return .thursday
        case .friday: return .friday
        case .saturday: return .saturday
        }
    }

    static func < (lhs: Weekday, rhs: Weekday) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

@Model
final class AlarmItem {
    @Attribute(.unique) var id: UUID
    var hour: Int
    var minute: Int
    var label: String
    var isEnabled: Bool
    var repeatDaysRaw: [Int]
    var soundRawValue: String
    var snoozeEnabled: Bool
    var snoozeDurationMinutes: Int
    var maxSnoozeCount: Int
    var missionConfigData: Data
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        hour: Int = 7,
        minute: Int = 0,
        label: String = "Morning Wake-Up",
        isEnabled: Bool = true,
        repeatDays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday],
        sound: AlarmSound = .riseDawn,
        snoozeEnabled: Bool = true,
        snoozeDurationMinutes: Int = 5,
        maxSnoozeCount: Int = 2,
        missionConfiguration: MissionConfiguration = MissionConfiguration(),
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.hour = max(0, min(23, hour))
        self.minute = max(0, min(59, minute))
        self.label = label
        self.isEnabled = isEnabled
        self.repeatDaysRaw = repeatDays.map(\.rawValue).sorted()
        self.soundRawValue = sound.rawValue
        self.snoozeEnabled = snoozeEnabled
        self.snoozeDurationMinutes = max(1, min(30, snoozeDurationMinutes))
        self.maxSnoozeCount = max(0, min(5, maxSnoozeCount))
        self.missionConfigData = (try? JSONEncoder().encode(missionConfiguration)) ?? Data()
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var repeatDays: Set<Weekday> {
        get { Set(repeatDaysRaw.compactMap(Weekday.init(rawValue:))) }
        set {
            repeatDaysRaw = newValue.map(\.rawValue).sorted()
            updatedAt = Date()
        }
    }

    var sound: AlarmSound {
        get { AlarmSound(rawValue: soundRawValue) ?? .riseDawn }
        set {
            soundRawValue = newValue.rawValue
            updatedAt = Date()
        }
    }

    var missionConfiguration: MissionConfiguration {
        get {
            guard !missionConfigData.isEmpty,
                  let decoded = try? JSONDecoder().decode(MissionConfiguration.self, from: missionConfigData) else {
                return MissionConfiguration()
            }
            return decoded
        }
        set {
            missionConfigData = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = Date()
        }
    }

    var formattedTime: String {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let date = Calendar.current.date(from: components) ?? Date()
        return Self.timeFormatter.string(from: date)
    }

    var repeatSummary: String {
        let days = repeatDays
        if days.isEmpty { return L10n.tr("One-time") }
        if days.count == 7 { return L10n.tr("Every day") }
        let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
        let weekends: Set<Weekday> = [.saturday, .sunday]
        if days == weekdays { return L10n.tr("Weekdays") }
        if days == weekends { return L10n.tr("Weekends") }
        return days.sorted().map(\.shortLabel).joined(separator: ", ")
    }

    func nextFireDate(after referenceDate: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard isEnabled else { return nil }

        var baseComponents = DateComponents()
        baseComponents.hour = hour
        baseComponents.minute = minute
        baseComponents.second = 0

        let days = repeatDays
        if days.isEmpty {
            return calendar.nextDate(
                after: referenceDate,
                matching: baseComponents,
                matchingPolicy: .nextTime
            )
        }

        var earliest: Date?
        for day in days {
            var comps = baseComponents
            comps.weekday = day.rawValue
            if let candidate = calendar.nextDate(
                after: referenceDate,
                matching: comps,
                matchingPolicy: .nextTime
            ) {
                if let currentEarliest = earliest {
                    if candidate < currentEarliest {
                        earliest = candidate
                    }
                } else {
                    earliest = candidate
                }
            }
        }
        return earliest
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()
}
