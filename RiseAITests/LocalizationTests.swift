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

    func testAppMarketingVersionIsUpdatedTo1_1_0() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        XCTAssertEqual(version, "1.1.0")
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
}
