// Issues #42 and #47 at the UI level: the app lock covers the app until the device owner is confirmed
// (with a scripted authenticator: `-uitest-app-lock`), and Settings leads to the feedback screen.
import XCTest

@MainActor
final class PrivacyAndFeedbackUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// Locked at launch: nothing of the app is reachable. The first (automatic) check fails, the app
    /// stays locked; the "Unlock" button asks again and opens it.
    func testAppLockCoversTheAppUntilUnlocked() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-app-lock", "fail,pass"]
        app.launch()

        let unlock = app.buttons["applock.unlockButton"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 20), "The lock screen is shown at launch.")
        XCTAssertTrue(app.staticTexts["applock.title"].exists)
        XCTAssertFalse(app.buttons["consent.grantButton"].exists, "Nothing behind the lock is reachable.")
        XCTAssertFalse(app.buttons["home.dailyCheckInButton"].exists)

        unlock.tap()
        XCTAssertTrue(app.buttons["consent.grantButton"].waitForExistence(timeout: 10),
                      "After a successful check the app is there.")
        XCTAssertFalse(unlock.exists, "The lock screen is gone.")

        // Giving consent reopens the store and rebuilds the app's root. That must not bring the lock
        // back, and must not have been a way round it.
        app.buttons["consent.grantButton"].tap()
        XCTAssertTrue(app.buttons["home.dailyCheckInButton"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["applock.unlockButton"].exists)
    }

    /// Going to the background locks again; coming back asks again.
    func testAppLockLocksAgainAfterBackground() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-app-lock", "pass,fail,pass"]
        app.launch()
        XCTAssertTrue(app.buttons["consent.grantButton"].waitForExistence(timeout: 20),
                      "The automatic check at launch passes: the app opens.")

        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()

        let unlock = app.buttons["applock.unlockButton"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 10), "Back from the background: locked (the check fails).")
        XCTAssertFalse(app.buttons["consent.grantButton"].exists)
        unlock.tap()
        XCTAssertTrue(app.buttons["consent.grantButton"].waitForExistence(timeout: 10))
    }

    /// Settings has the app-lock switch (off) and the feedback row. While the project has no mailbox of
    /// its own, feedback leads to the public project page, with the warning that it is public.
    func testSettingsShowAppLockAndFeedback() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset"]
        app.launch()
        let grant = app.buttons["consent.grantButton"]
        XCTAssertTrue(grant.waitForExistence(timeout: 20))
        grant.tap()
        let settings = app.buttons["home.settingsButton"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()

        let toggle = app.switches["settings.appLock.toggle"]
        var swipes = 0
        while !toggle.exists && swipes < 10 { app.swipeUp(); swipes += 1 }
        XCTAssertTrue(toggle.exists, "Settings has the app-lock switch.")
        XCTAssertEqual(toggle.value as? String, "0", "The app lock is off unless the user turns it on.")

        let feedback = app.descendants(matching: .any)["settings.feedback.entry"]
        swipes = 0
        while !feedback.isHittable && swipes < 10 { app.swipeUp(); swipes += 1 }
        XCTAssertTrue(feedback.isHittable, "Settings has the feedback row.")
        feedback.tap()

        XCTAssertTrue(app.descendants(matching: .any)["feedback.openIssues"].waitForExistence(timeout: 10),
                      "Without a project mailbox, feedback goes to the project page.")
        XCTAssertTrue(app.descendants(matching: .any)["feedback.issuesWarning"].exists)
        XCTAssertFalse(app.buttons["feedback.writeMail"].exists, "No e-mail to a placeholder address.")
    }
}
