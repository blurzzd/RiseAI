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
        case .system: return L10n.tr("System")
        case .light: return L10n.tr("Light")
        case .dark: return L10n.tr("Dark")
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
/// API keys for every AI provider are NEVER stored here — they live exclusively in KeychainService.
final class UserPreferencesStore: ObservableObject {
    static let defaultModelID = AIProvider.gemini.defaultModelID

    static let fallbackModelOptions: [String] = AIProvider.gemini.fallbackModelOptions

    private let defaults: UserDefaults

    private enum Keys {
        static let hasCompletedOnboarding = "riseai.pref.hasCompletedOnboarding"
        static let selectedAIProvider = "riseai.pref.selectedAIProvider"
        static let selectedGeminiModel = "riseai.pref.selectedGeminiModel"
        static let selectedOpenAIModel = "riseai.pref.selectedOpenAIModel"
        static let selectedAnthropicModel = "riseai.pref.selectedAnthropicModel"
        static let selectedDeepSeekModel = "riseai.pref.selectedDeepSeekModel"
        static let selectedCustomModel = "riseai.pref.selectedCustomModel"
        static let customProviderBaseURL = "riseai.pref.customProviderBaseURL"
        static let appearancePreference = "riseai.pref.appearancePreference"
        static let languagePreference = "riseai.pref.languagePreference"
        static let savePhotoHistory = "riseai.pref.savePhotoHistory"
        static let hapticsEnabled = "riseai.pref.hapticsEnabled"
        static let alarmVolumeBoost = "riseai.pref.alarmVolumeBoost"
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    @Published var selectedAIProvider: AIProvider {
        didSet { defaults.set(selectedAIProvider.rawValue, forKey: Keys.selectedAIProvider) }
    }

    @Published var selectedGeminiModel: String {
        didSet {
            let trimmed = selectedGeminiModel.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? AIProvider.gemini.defaultModelID : trimmed, forKey: Keys.selectedGeminiModel)
        }
    }

    @Published var selectedOpenAIModel: String {
        didSet {
            let trimmed = selectedOpenAIModel.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? AIProvider.openai.defaultModelID : trimmed, forKey: Keys.selectedOpenAIModel)
        }
    }

    @Published var selectedAnthropicModel: String {
        didSet {
            let trimmed = selectedAnthropicModel.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? AIProvider.anthropic.defaultModelID : trimmed, forKey: Keys.selectedAnthropicModel)
        }
    }

    @Published var selectedDeepSeekModel: String {
        didSet {
            let trimmed = selectedDeepSeekModel.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? AIProvider.deepseek.defaultModelID : trimmed, forKey: Keys.selectedDeepSeekModel)
        }
    }

    @Published var selectedCustomModel: String {
        didSet {
            let trimmed = selectedCustomModel.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? AIProvider.custom.defaultModelID : trimmed, forKey: Keys.selectedCustomModel)
        }
    }

    @Published var customProviderBaseURL: String {
        didSet {
            defaults.set(customProviderBaseURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.customProviderBaseURL)
        }
    }

    @Published var appearancePreference: AppearancePreference {
        didSet { defaults.set(appearancePreference.rawValue, forKey: Keys.appearancePreference) }
    }

    @Published var languagePreference: AppLanguage {
        didSet {
            defaults.set(languagePreference.rawValue, forKey: Keys.languagePreference)
            L10n.apply(language: languagePreference)
        }
    }

    /// Defaults to false so captured mission photos are discarded immediately after AI verification.
    @Published var savePhotoHistory: Bool {
        didSet { defaults.set(savePhotoHistory, forKey: Keys.savePhotoHistory) }
    }

    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    @Published var alarmVolumeBoost: Bool {
        didSet { defaults.set(alarmVolumeBoost, forKey: Keys.alarmVolumeBoost) }
    }

    var activeModelID: String {
        get { selectedModel(for: selectedAIProvider) }
        set { setSelectedModel(newValue, for: selectedAIProvider) }
    }

    var activeAIConfiguration: AIProviderConfiguration {
        AIProviderConfiguration(
            provider: selectedAIProvider,
            modelID: selectedModel(for: selectedAIProvider),
            customBaseURL: customProviderBaseURL
        )
    }

    func selectedModel(for provider: AIProvider) -> String {
        switch provider {
        case .gemini: return selectedGeminiModel
        case .openai: return selectedOpenAIModel
        case .anthropic: return selectedAnthropicModel
        case .deepseek: return selectedDeepSeekModel
        case .custom: return selectedCustomModel
        }
    }

    func setSelectedModel(_ modelID: String, for provider: AIProvider) {
        let trimmed = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = trimmed.isEmpty ? provider.defaultModelID : trimmed
        switch provider {
        case .gemini: selectedGeminiModel = resolved
        case .openai: selectedOpenAIModel = resolved
        case .anthropic: selectedAnthropicModel = resolved
        case .deepseek: selectedDeepSeekModel = resolved
        case .custom: selectedCustomModel = resolved
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)

        if let rawProvider = defaults.string(forKey: Keys.selectedAIProvider),
           let parsedProvider = AIProvider(rawValue: rawProvider) {
            self.selectedAIProvider = parsedProvider
        } else {
            self.selectedAIProvider = .gemini
        }

        let savedGemini = defaults.string(forKey: Keys.selectedGeminiModel)
        self.selectedGeminiModel = (savedGemini?.isEmpty == false) ? savedGemini! : AIProvider.gemini.defaultModelID

        let savedOpenAI = defaults.string(forKey: Keys.selectedOpenAIModel)
        self.selectedOpenAIModel = (savedOpenAI?.isEmpty == false) ? savedOpenAI! : AIProvider.openai.defaultModelID

        let savedAnthropic = defaults.string(forKey: Keys.selectedAnthropicModel)
        self.selectedAnthropicModel = (savedAnthropic?.isEmpty == false) ? savedAnthropic! : AIProvider.anthropic.defaultModelID

        let savedDeepSeek = defaults.string(forKey: Keys.selectedDeepSeekModel)
        self.selectedDeepSeekModel = (savedDeepSeek?.isEmpty == false) ? savedDeepSeek! : AIProvider.deepseek.defaultModelID

        let savedCustom = defaults.string(forKey: Keys.selectedCustomModel)
        self.selectedCustomModel = (savedCustom?.isEmpty == false) ? savedCustom! : AIProvider.custom.defaultModelID

        self.customProviderBaseURL = defaults.string(forKey: Keys.customProviderBaseURL) ?? ""

        if let rawAppearance = defaults.string(forKey: Keys.appearancePreference),
           let parsed = AppearancePreference(rawValue: rawAppearance) {
            self.appearancePreference = parsed
        } else {
            self.appearancePreference = .system
        }

        if let rawLanguage = defaults.string(forKey: Keys.languagePreference),
           let parsedLanguage = AppLanguage(rawValue: rawLanguage) {
            self.languagePreference = parsedLanguage
        } else {
            self.languagePreference = .system
        }
        self.savePhotoHistory = defaults.bool(forKey: Keys.savePhotoHistory)
        self.hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.alarmVolumeBoost = defaults.object(forKey: Keys.alarmVolumeBoost) as? Bool ?? true
        L10n.apply(language: self.languagePreference)
    }
}
