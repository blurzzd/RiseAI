import XCTest

final class RiseAIUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppLaunchesSuccessfully() throws {
        let app = XCUIApplication()
        app.launch()

        // Fresh simulator launch shows either onboarding welcome or the main dashboard.
        let welcomeTitle = app.staticTexts["onboarding_welcome_title"]
        let homeQuickAdd = app.buttons["home_quick_create_alarm_button"]

        let launched = welcomeTitle.waitForExistence(timeout: 8) || homeQuickAdd.waitForExistence(timeout: 8)
        XCTAssertTrue(launched, "RiseAI should render either Onboarding or Home Dashboard on launch.")
    }
}
