import Foundation

enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case english = "en"
    case german = "de"
    case french = "fr"
    case hungarian = "hu"

    var id: String { rawValue }

    /// Native display name so users can always recognize their own language regardless of the active UI language.
    var displayName: String {
        switch self {
        case .system: return L10n.tr("System (iPhone)")
        case .english: return "English"
        case .german: return "Deutsch"
        case .french: return "Français"
        case .hungarian: return "Magyar"
        }
    }

    var languageCode: String? {
        switch self {
        case .system: return nil
        case .english: return "en"
        case .german: return "de"
        case .french: return "fr"
        case .hungarian: return "hu"
        }
    }

    var resolvedLocale: Locale {
        if let code = languageCode {
            return Locale(identifier: code)
        }
        return .autoupdatingCurrent
    }
}

enum L10n {
    private static let lock = NSLock()
    private static var _overrideLanguageCode: String?

    static var overrideLanguageCode: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _overrideLanguageCode
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            _overrideLanguageCode = newValue
        }
    }

    static func apply(language: AppLanguage) {
        overrideLanguageCode = language.languageCode
    }

    static var activeBundle: Bundle {
        if let code = overrideLanguageCode,
           let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    static var activeLocale: Locale {
        if let code = overrideLanguageCode {
            return Locale(identifier: code)
        }
        return .current
    }

    static func tr(_ key: String) -> String {
        activeBundle.localizedString(forKey: key, value: nil, table: "Localizable")
    }

    static func fmt(_ key: String, _ args: CVarArg...) -> String {
        String(format: tr(key), locale: activeLocale, arguments: args)
    }
}
