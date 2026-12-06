import Combine
import Foundation
import SwiftUI

enum AppearancePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Stores ONLY non-sensitive local preferences in UserDefaults.
/// Gemini API keys are NEVER stored here — they live exclusively in KeychainService.
final class UserPreferencesStore: ObservableObject {
    static let defaultModelID = "gemini-2.5-flash"

    static let fallbackModelOptions: [String] = [
        "gemini-2.5-flash",
        "gemini-2.5-pro",
        "gemini-2.5-flash-lite",
        "gemini-2.0-flash"
    ]

    private let defaults: UserDefaults

    private enum Keys {
        static let hasCompletedOnboarding = "riseai.pref.hasCompletedOnboarding"
        static let selectedGeminiModel = "riseai.pref.selectedGeminiModel"
        static let appearancePreference = "riseai.pref.appearancePreference"
        static let savePhotoHistory = "riseai.pref.savePhotoHistory"
        static let hapticsEnabled = "riseai.pref.hapticsEnabled"
        static let alarmVolumeBoost = "riseai.pref.alarmVolumeBoost"
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    @Published var selectedGeminiModel: String {
        didSet {
            let trimmed = selectedGeminiModel.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? Self.defaultModelID : trimmed, forKey: Keys.selectedGeminiModel)
        }
    }

    @Published var appearancePreference: AppearancePreference {
        didSet { defaults.set(appearancePreference.rawValue, forKey: Keys.appearancePreference) }
    }

    /// Defaults to false so captured mission photos are discarded immediately after Gemini verification.
    @Published var savePhotoHistory: Bool {
        didSet { defaults.set(savePhotoHistory, forKey: Keys.savePhotoHistory) }
    }

    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    @Published var alarmVolumeBoost: Bool {
        didSet { defaults.set(alarmVolumeBoost, forKey: Keys.alarmVolumeBoost) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
        let savedModel = defaults.string(forKey: Keys.selectedGeminiModel)
        self.selectedGeminiModel = (savedModel?.isEmpty == false) ? savedModel! : Self.defaultModelID
        if let rawAppearance = defaults.string(forKey: Keys.appearancePreference),
           let parsed = AppearancePreference(rawValue: rawAppearance) {
            self.appearancePreference = parsed
        } else {
            self.appearancePreference = .system
        }
        self.savePhotoHistory = defaults.bool(forKey: Keys.savePhotoHistory)
        self.hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.alarmVolumeBoost = defaults.object(forKey: Keys.alarmVolumeBoost) as? Bool ?? true
    }
}
