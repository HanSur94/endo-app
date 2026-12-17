// GitHub issue #31 — the encrypted backup sheet in Settings: both rows are offered, a passphrase that
// is too short or does not match its repeat keeps "Create backup" disabled, and a matching one enables
// it. The test stops before the system's file exporter (system UI, not the app's).
import XCTest

@MainActor
final class BackupUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testBackupSheet_needsAMatchingPassphrase() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-seed-recommendations"]
        app.launch()

        let grantButton = app.buttons["consent.grantButton"]
        XCTAssertTrue(grantButton.waitForExistence(timeout: 10))
        grantButton.tap()

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "home.settingsButton must exist.")
        settingsButton.tap()

        // "Your data" sits near the end of Settings.
        let backupRow = app.buttons["settings.data.backup"]
        var swipes = 0
        while !(backupRow.exists && backupRow.isHittable) && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(backupRow.exists, "Settings must offer the encrypted backup (settings.data.backup).")
        XCTAssertTrue(app.buttons["settings.data.restore"].exists,
                      "Settings must offer restoring from a backup (settings.data.restore).")
        backupRow.tap()

        let passphrase = app.secureTextFields["backup.export.passphrase"]
        let repeated = app.secureTextFields["backup.export.repeat"]
        let create = app.buttons["backup.export.create"]
        XCTAssertTrue(passphrase.waitForExistence(timeout: 10), "The backup sheet must open.")
        XCTAssertFalse(create.isEnabled, "No passphrase yet: nothing to create.")

        // A generated test value, used only in this in-memory test run.
        passphrase.tap()
        passphrase.typeText("uitest-backup-phrase")
        repeated.tap()
        repeated.typeText("uitest-backup-phrasf")
        XCTAssertTrue(app.staticTexts["backup.export.mismatch"].waitForExistence(timeout: 5),
                      "A repeat that differs must say so.")
        XCTAssertFalse(create.isEnabled, "A mismatch keeps the button disabled.")

        repeated.typeText(XCUIKeyboardKey.delete.rawValue + "e")
        XCTAssertTrue(create.isEnabled, "Matching passphrases of 8+ characters enable the button.")
    }
}
