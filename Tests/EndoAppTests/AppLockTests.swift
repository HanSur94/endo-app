// Issue #42: the app-lock state machine, driven by a scripted authenticator (no biometrics involved),
// the cover rule, and the stores' file-protection class.
import Foundation
import SwiftData
import Testing
@testable import EndoApp

@MainActor
@Suite("App lock (#42)")
struct AppLockTests {

    private func defaults() -> UserDefaults {
        let name = "applock-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func enabledLock(_ answers: [Bool], _ defaults: UserDefaults? = nil) -> (AppLock, ScriptedDeviceAuthenticator) {
        let defaults = defaults ?? self.defaults()
        defaults.set(true, forKey: AppLock.enabledKey)
        let authenticator = ScriptedDeviceAuthenticator(answers)
        return (AppLock(defaults: defaults, authenticator: authenticator), authenticator)
    }

    // MARK: Off by default

    @Test func offByDefault_neverLocksAndNeverAsks() async {
        let authenticator = ScriptedDeviceAuthenticator([true])
        let lock = AppLock(defaults: defaults(), authenticator: authenticator)
        #expect(!lock.isEnabled)
        #expect(lock.state == .unlocked)
        await lock.appDidBecomeActive()
        lock.appDidEnterBackground()
        await lock.appDidBecomeActive()
        await lock.unlock()
        #expect(lock.state == .unlocked)
        #expect(authenticator.reasons.isEmpty, "A lock that is off never shows a system prompt.")
    }

    // MARK: Launch

    @Test func enabled_isLockedAtLaunch_andUnlocksOnSuccess() async {
        let (lock, authenticator) = enabledLock([true])
        #expect(lock.state == .locked, "Locked before anything is shown.")
        #expect(lock.isLocked)
        await lock.appDidBecomeActive()
        #expect(lock.state == .unlocked)
        #expect(authenticator.reasons == [AppLockCopy.unlockReason])
    }

    @Test func failedOrCancelledPrompt_staysLocked_andDoesNotAskAgainByItself() async {
        let (lock, authenticator) = enabledLock([false, true])
        await lock.appDidBecomeActive()
        #expect(lock.state == .locked)
        // The system prompt going away makes the app active again: that must not prompt in a loop.
        await lock.appDidBecomeActive()
        await lock.appDidBecomeActive()
        #expect(authenticator.reasons.count == 1)
        #expect(lock.state == .locked)
        // The button asks again.
        await lock.unlock()
        #expect(lock.state == .unlocked)
        #expect(authenticator.reasons.count == 2)
    }

    // MARK: Background

    @Test func backgroundLocksAgain_andTheNextForegroundAsksOnce() async {
        let (lock, authenticator) = enabledLock([true, false, true])
        await lock.appDidBecomeActive()
        #expect(lock.state == .unlocked)

        lock.appDidEnterBackground()
        #expect(lock.state == .locked)
        await lock.appDidBecomeActive()          // answer: false
        #expect(lock.state == .locked)
        await lock.appDidBecomeActive()          // no second automatic prompt
        #expect(authenticator.reasons.count == 2)
        await lock.unlock()                      // answer: true
        #expect(lock.state == .unlocked)
    }

    /// Becoming inactive (the Face ID sheet, Control Centre, a system alert) is not "background".
    @Test func becomingActiveWhileUnlockedDoesNothing() async {
        let (lock, authenticator) = enabledLock([true])
        await lock.appDidBecomeActive()
        await lock.appDidBecomeActive()
        #expect(lock.state == .unlocked)
        #expect(authenticator.reasons.count == 1)
    }

    /// The app goes to the background while the prompt is up; the prompt's late "success" must not
    /// open an app that was locked again in the meantime.
    @Test func answerToAnOvertakenPromptIsIgnored() async {
        final class SlowAuthenticator: DeviceAuthenticating {
            var continuation: CheckedContinuation<Bool, Never>?
            func canAuthenticate() -> Bool { true }
            func authenticate(reason: String) async -> Bool {
                await withCheckedContinuation { continuation = $0 }
            }
        }
        let defaults = defaults()
        defaults.set(true, forKey: AppLock.enabledKey)
        let authenticator = SlowAuthenticator()
        let lock = AppLock(defaults: defaults, authenticator: authenticator)

        let attempt = Task { await lock.unlock() }
        while authenticator.continuation == nil { await Task.yield() }
        #expect(lock.state == .authenticating)
        lock.appDidEnterBackground()
        #expect(lock.state == .locked)
        authenticator.continuation?.resume(returning: true)
        await attempt.value
        #expect(lock.state == .locked, "Still locked: that prompt belonged to the previous session.")
    }

    // MARK: The setting

    @Test func turningOnNeedsASuccessfulCheck_andIsStoredOnThisDevice() async {
        let defaults = defaults()
        let lock = AppLock(defaults: defaults, authenticator: ScriptedDeviceAuthenticator([false, true]))
        #expect(await lock.setEnabled(true) == false, "A failed check leaves the lock off.")
        #expect(defaults.bool(forKey: AppLock.enabledKey) == false)

        #expect(await lock.setEnabled(true) == true)
        #expect(defaults.bool(forKey: AppLock.enabledKey) == true)
        #expect(lock.state == .unlocked, "The user has just authenticated: no lock screen on top.")

        // The next launch starts locked.
        #expect(AppLock(defaults: defaults, authenticator: ScriptedDeviceAuthenticator([true])).state == .locked)
    }

    @Test func turningOffNeedsASuccessfulCheckToo() async {
        let defaults = defaults()
        let (lock, authenticator) = enabledLock([true, false, true], defaults)
        await lock.appDidBecomeActive()
        #expect(await lock.setEnabled(false) == true, "A failed check leaves the lock on.")
        #expect(defaults.bool(forKey: AppLock.enabledKey) == true)
        #expect(await lock.setEnabled(false) == false)
        #expect(defaults.bool(forKey: AppLock.enabledKey) == false)
        #expect(authenticator.reasons.last == AppLockCopy.disableReason)
        lock.appDidEnterBackground()
        #expect(lock.state == .unlocked, "Off means off.")
    }

    @Test func withoutADevicePasscodeTheLockCannotBeTurnedOn() async {
        let authenticator = ScriptedDeviceAuthenticator([true])
        authenticator.available = false
        let lock = AppLock(defaults: defaults(), authenticator: authenticator)
        #expect(!lock.isAvailable)
        #expect(await lock.setEnabled(true) == false)
        #expect(authenticator.reasons.isEmpty)
    }

    /// The passcode was removed from the device after the lock was turned on: there is nothing to ask
    /// for any more, and the user must not be shut out of their own log.
    @Test func passcodeRemovedLater_opensAndSwitchesTheLockOff() async {
        let defaults = defaults()
        let (lock, authenticator) = enabledLock([false], defaults)
        authenticator.available = false
        await lock.appDidBecomeActive()
        #expect(lock.state == .unlocked)
        #expect(!lock.isEnabled)
        #expect(defaults.bool(forKey: AppLock.enabledKey) == false)
    }

    /// A UI-test fixture must not write the tester's real setting.
    @Test func anOverrideIsNotStored() async {
        let defaults = defaults()
        let lock = AppLock(defaults: defaults, authenticator: ScriptedDeviceAuthenticator([true]), enabledOverride: true)
        #expect(lock.state == .locked)
        await lock.unlock()
        #expect(await lock.setEnabled(false) == false)
        #expect(defaults.object(forKey: AppLock.enabledKey) == nil)
    }

    // MARK: The cover

    @Test func coverRule() {
        // Locked: always covered.
        #expect(PrivacyShield.needsCover(appIsActive: true, hasBeenActive: true, isLocked: true))
        #expect(PrivacyShield.needsCover(appIsActive: false, hasBeenActive: false, isLocked: true))
        // Not in front (app switcher, Control Centre, a system sheet): covered, lock or no lock.
        #expect(PrivacyShield.needsCover(appIsActive: false, hasBeenActive: true, isLocked: false))
        // In front and open: the content.
        #expect(!PrivacyShield.needsCover(appIsActive: true, hasBeenActive: true, isLocked: false))
        // Still launching: the launch screen is on; no cover flashes in between.
        #expect(!PrivacyShield.needsCover(appIsActive: false, hasBeenActive: false, isLocked: false))
    }

    // MARK: A store reopen keeps the lock (the root view is rebuilt on a consent change)

    @Test func reopeningTheStoreKeepsTheSameLock() async {
        var options = LaunchOptions()
        options.uiTestReset = true
        options.appLockAnswers = [false]
        let first = PrivacyServices.resolve(carriedOver: nil, options: options)
        #expect(first.lock.isLocked, "`-uitest-app-lock` starts locked.")
        // What `AppDependencies(options:replacing:)` does when the store is reopened.
        let second = PrivacyServices.resolve(carriedOver: first, options: options)
        #expect(second.lock === first.lock)
        #expect(second.shield === first.shield)
        #expect(second.lock.isLocked, "A reopen does not open a locked app.")

        // And an app that was unlocked is not locked again by a reopen (giving consent reopens the store).
        options.appLockAnswers = [true]
        let open = PrivacyServices.resolve(carriedOver: nil, options: options)
        await open.lock.unlock()
        #expect(!open.lock.isLocked)
        #expect(!PrivacyServices.resolve(carriedOver: open, options: options).lock.isLocked)
    }

    @Test func aUITestRunWithoutTheArgumentIsNeverLocked() {
        var options = LaunchOptions()
        options.uiTestReset = true
        #expect(!PrivacyServices.resolve(carriedOver: nil, options: options).lock.isLocked)
    }

    @Test func launchArgumentIsParsed() {
        #expect(LaunchOptions.parse(["-uitest-reset", "-uitest-app-lock", "fail,pass"]).appLockAnswers == [false, true])
        #expect(LaunchOptions.parse(["-uitest-app-lock", "pass"]).appLockAnswers == nil, "Only with the in-memory store.")
        #expect(LaunchOptions.parse(["-uitest-reset"]).appLockAnswers == nil)
    }

    @Test func copyIsPlain() {
        for text in AppLockCopy.auditableStrings {
            #expect(!text.isEmpty)
            for verb in ClaimsPolicy.forbiddenVerbs { #expect(!text.lowercased().contains(verb.lowercased()), "\(text)") }
        }
    }
}

@Suite("Store file protection (#42)")
struct StoreFileProtectionTests {

    /// Not `complete`: iCloud sync imports in the background while the phone is locked, and a store
    /// that cannot be opened then would be taken for a broken one.
    @Test func storesStayReadableAfterFirstUnlock() {
        #expect(StoreFileProtection.storeClass == .completeUntilFirstUserAuthentication)
    }

    @Test func coversTheStoreAndItsSidecars_andSkipsWhatIsNotThere() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("protect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = dir.appendingPathComponent("default.store")
        #expect(StoreFileProtection.files(of: store).map(\.lastPathComponent)
            == ["default.store", "default.store-wal", "default.store-shm"])

        #expect(StoreFileProtection.apply(to: store).isEmpty, "Nothing there yet.")
        try Data("a".utf8).write(to: store)
        try Data("b".utf8).write(to: URL(fileURLWithPath: store.path + "-wal"))
        let applied = StoreFileProtection.apply(to: store).map(\.lastPathComponent)
        #expect(applied == ["default.store", "default.store-wal"])
        // The Simulator has no data protection and may not report the class; a device does.
        if let reported = try FileManager.default.attributesOfItem(atPath: store.path)[.protectionKey] as? FileProtectionType {
            #expect(reported == StoreFileProtection.storeClass)
        }
    }

    /// Both stores are real files that the app can find: the synced store through its configuration,
    /// the local one at `LocalStore.defaultURL`.
    @Test func bothStoresAreReached() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("protect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let mainURL = dir.appendingPathComponent("default.store")
        let localURL = dir.appendingPathComponent(LocalStore.fileName)
        let main = try makeModelContainer(url: mainURL)
        let local = try LocalStore.makeContainer(inMemory: false, url: localURL)
        #expect(main.configurations.map(\.url) == [mainURL])
        #expect(local.configurations.map(\.url) == [localURL])
        StoreFileProtection.apply(to: main)
        StoreFileProtection.apply(to: local)
        // An in-memory container has no file and is left alone.
        StoreFileProtection.apply(to: try makeModelContainer(inMemory: true))
        #expect(FileManager.default.fileExists(atPath: mainURL.path))
        #expect(FileManager.default.fileExists(atPath: localURL.path))
    }
}
