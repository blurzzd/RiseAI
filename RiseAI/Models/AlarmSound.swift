import Foundation
import UserNotifications

enum AlarmSound: String, CaseIterable, Codable, Identifiable, Sendable {
    case riseDawn = "RiseDawn"
    case solarPulse = "SolarPulse"
    case horizonChime = "HorizonChime"
    case urgentBeacon = "UrgentBeacon"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .riseDawn:
            return "Rise Dawn"
        case .solarPulse:
            return "Solar Pulse"
        case .horizonChime:
            return "Horizon Chime"
        case .urgentBeacon:
            return "Urgent Beacon"
        }
    }

    var subtitle: String {
        switch self {
        case .riseDawn:
            return "Warm ascending morning chimes"
        case .solarPulse:
            return "Rhythmic uplifting synth pulse"
        case .horizonChime:
            return "Gentle resonant bell chords"
        case .urgentBeacon:
            return "High-clarity dual-tone wake alert"
        }
    }

    var fileName: String {
        "\(rawValue).wav"
    }

    var bundleURL: URL? {
        Bundle.main.url(forResource: rawValue, withExtension: "wav")
    }

    var notificationSound: UNNotificationSound {
        if bundleURL != nil {
            return UNNotificationSound(named: UNNotificationSoundName(rawValue: fileName))
        }
        return .default
    }
}
