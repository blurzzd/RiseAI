import Foundation
import XCTest
@testable import RiseAI

final class LocalizationTests: XCTestCase {
    private func loadStringsTable(for languageCode: String) -> [String: String]? {
        guard let lprojPath = Bundle.main.path(forResource: languageCode, ofType: "lproj"),
              let lprojBundle = Bundle(path: lprojPath),
              let stringsURL = lprojBundle.url(forResource: "Localizable", withExtension: "strings"),
              let dict = NSDictionary(contentsOf: stringsURL) as? [String: String] else {
            return nil
        }
        return dict
    }

    func testAppMarketingVersionIsUpdatedTo1_2_0() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        XCTAssertEqual(version, "1.2.0")
    }

    func testAllSupportedLocalizationBundlesExistWithCompleteKeys() {
        guard let english = loadStringsTable(for: "en") else {
            return XCTFail("Missing en.lproj/Localizable.strings in main bundle")
        }
        XCTAssertGreaterThan(english.count, 100)

        for lang in ["de", "fr", "hu"] {
            guard let localized = loadStringsTable(for: lang) else {
                XCTFail("Missing \(lang).lproj/Localizable.strings in main bundle")
                continue
            }

            let missingKeys = Set(english.keys).subtracting(Set(localized.keys))
            XCTAssertTrue(missingKeys.isEmpty, "Language '\(lang)' is missing keys: \(missingKeys.sorted())")

            for (key, value) in localized {
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty value for '\(key)' in \(lang)")
            }
        }
    }

    func testCoreStringsAreProperlyTranslatedInGermanFrenchAndHungarian() {
        let de = loadStringsTable(for: "de")
        let fr = loadStringsTable(for: "fr")
        let hu = loadStringsTable(for: "hu")
        let en = loadStringsTable(for: "en")

        XCTAssertEqual(en?["Welcome to RiseAI"], "Welcome to RiseAI")
        XCTAssertEqual(de?["Welcome to RiseAI"], "Willkommen bei RiseAI")
        XCTAssertEqual(fr?["Welcome to RiseAI"], "Bienvenue sur RiseAI")
        XCTAssertEqual(hu?["Welcome to RiseAI"], "Üdvözöl a RiseAI")

        XCTAssertEqual(de?["Language"], "Sprache")
        XCTAssertEqual(fr?["Language"], "Langue")
        XCTAssertEqual(hu?["Language"], "Nyelv")

        XCTAssertEqual(de?["Alarms"], "Wecker")
        XCTAssertEqual(fr?["Alarms"], "Alarmes")
        XCTAssertEqual(hu?["Alarms"], "Ébresztők")

        XCTAssertEqual(de?["Settings"], "Einstellungen")
        XCTAssertEqual(fr?["Settings"], "Réglages")
        XCTAssertEqual(hu?["Settings"], "Beállítások")

        XCTAssertEqual(de?["Custom Provider"], "Eigener Anbieter")
        XCTAssertEqual(fr?["Custom Provider"], "Fournisseur personnalisé")
        XCTAssertEqual(hu?["Custom Provider"], "Egyéni szolgáltató")
    }

    func testInAppLanguageOverrideSwitchesTranslationsLive() {
        defer { L10n.apply(language: .system) }

        L10n.apply(language: .english)
        XCTAssertEqual(L10n.tr("Alarms"), "Alarms")
        XCTAssertEqual(L10n.tr("Language"), "Language")

        L10n.apply(language: .german)
        XCTAssertEqual(L10n.tr("Alarms"), "Wecker")
        XCTAssertEqual(L10n.tr("Language"), "Sprache")

        L10n.apply(language: .french)
        XCTAssertEqual(L10n.tr("Alarms"), "Alarmes")
        XCTAssertEqual(L10n.tr("Language"), "Langue")

        L10n.apply(language: .hungarian)
        XCTAssertEqual(L10n.tr("Alarms"), "Ébresztők")
        XCTAssertEqual(L10n.tr("Language"), "Nyelv")

        L10n.apply(language: .system)
        XCTAssertNil(L10n.overrideLanguageCode)
    }

    func testLanguagePreferencePersistsAndAppliesToL10n() {
        let suiteName = "com.riseai.tests.language.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            L10n.apply(language: .system)
        }

        let prefs = UserPreferencesStore(defaults: defaults)
        XCTAssertEqual(prefs.languagePreference, .system)
        XCTAssertNil(L10n.overrideLanguageCode)

        prefs.languagePreference = .hungarian
        XCTAssertEqual(L10n.overrideLanguageCode, "hu")
        XCTAssertEqual(L10n.tr("Settings"), "Beállítások")

        let reloaded = UserPreferencesStore(defaults: defaults)
        XCTAssertEqual(reloaded.languagePreference, .hungarian)
        XCTAssertEqual(reloaded.languagePreference.resolvedLocale.identifier, "hu")
    }
}
