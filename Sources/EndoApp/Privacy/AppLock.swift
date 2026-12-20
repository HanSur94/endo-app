// The optional app lock (issue #42).
//
// Off by default. When the user turns it on in Settings, OpenEndo asks for the device owner (Face ID
// or Touch ID, with the device passcode as the fallback: `LAPolicy.deviceOwnerAuthentication`) at
// launch and every time it comes back from the background.
//
// The SETTING lives in `UserDefaults` on this device only. It is not health data, it is not in the
// synced store, and a second device decides for itself.
//
// `AppLock` is the state machine; it knows nothing about `LocalAuthentication`. The system call sits
// behind `DeviceAuthenticating`, so the tests drive the lock with a scripted authenticator.
import Foundation
import LocalAuthentication
import Observation

/// Asks the device to confirm that its owner is holding it.
@MainActor
protocol DeviceAuthenticating {
    /// Whether the device can do that at all: a passcode is set (biometrics are optional on top).
    func canAuthenticate() -> Bool
    /// Ask. `reason` is shown in the system prompt. Returns `true` only on success.
    func authenticate(reason: String) async -> Bool
}

/// The real thing: biometrics, falling back to the device passcode.
struct SystemDeviceAuthenticator: DeviceAuthenticating {
    func canAuthenticate() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func authenticate(reason: String) async -> Bool {
        // A fresh context each time: a used one remembers its last result.
        let context = LAContext()
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            // Cancelled, failed, or not available: all of them leave the app locked.
            return false
        }
    }
}

enum AppLockCopy {
    static let lockedTitle = String(localized: "OpenEndo is locked")
    static let lockedBody = String(localized: "Unlock to see your log.")
    static let unlock = String(localized: "Unlock")
    static let unlockReason = String(localized: "Unlock OpenEndo")
    static let enableReason = String(localized: "Turn on the app lock")
    static let disableReason = String(localized: "Turn off the app lock")
    static let sectionTitle = String(localized: "App lock")
    static let toggle = String(localized: "Lock OpenEndo")
    static let footer = String(localized: "Asks for Face ID, Touch ID or your device passcode when you open OpenEndo and after it was in the background. This setting stays on this device.")
    static let unavailableFooter = String(localized: "Set a passcode for this device in the Settings app to use the app lock.")

    static var auditableStrings: [String] {
        [lockedTitle, lockedBody, unlock, unlockReason, enableReason, disableReason, sectionTitle, toggle,
         footer, unavailableFooter]
    }
}

@MainActor
@Observable
final class AppLock {
    enum State: Equatable {
        /// The content is shown.
        case unlocked
        /// The content is covered; an unlock has to succeed first.
        case locked
        /// The system prompt is up.
        case authenticating
    }

    static let enabledKey = "appLock.enabled"

    private(set) var state: State
    /// The user's setting (device-local).
    private(set) var isEnabled: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let authenticator: any DeviceAuthenticating
    /// Stored only when the setting really comes from `defaults` (not for a UI-test fixture).
    @ObservationIgnored private let persists: Bool
    /// One automatic prompt per lock: the system prompt makes the app inactive and active again, and a
    /// cancelled prompt must not come straight back. After that the user taps "Unlock".
    @ObservationIgnored private var automaticAttemptPending: Bool
    /// Counts lock events, so the answer to a prompt that was overtaken by a new lock is ignored.
    @ObservationIgnored private var generation = 0

    /// - Parameter enabledOverride: a UI-test fixture switches the lock on for one launch without
    ///   touching the stored setting.
    init(
        defaults: UserDefaults = .standard,
        authenticator: any DeviceAuthenticating = SystemDeviceAuthenticator(),
        enabledOverride: Bool? = nil
    ) {
        self.defaults = defaults
        self.authenticator = authenticator
        self.persists = enabledOverride == nil
        let enabled = enabledOverride ?? defaults.bool(forKey: Self.enabledKey)
        self.isEnabled = enabled
        // Locked from the first frame of a launch.
        self.state = enabled ? .locked : .unlocked
        self.automaticAttemptPending = enabled
    }

    /// The content must not be visible.
    var isLocked: Bool { state != .unlocked }

    /// Whether the switch in Settings can be used: the device has a passcode.
    var isAvailable: Bool { authenticator.canAuthenticate() }

    // MARK: - App life cycle

    /// The app went to the background: lock. A prompt that is still up no longer counts.
    func appDidEnterBackground() {
        guard isEnabled else { return }
        generation += 1
        state = .locked
        automaticAttemptPending = true
    }

    /// The app is in front again (also right after launch): ask once, by itself.
    func appDidBecomeActive() async {
        guard isEnabled, state == .locked, automaticAttemptPending else { return }
        await unlock()
    }

    // MARK: - Unlocking

    /// Ask the device owner and unlock on success. Also what the "Unlock" button does.
    func unlock() async {
        guard isEnabled, state == .locked else { return }
        automaticAttemptPending = false
        guard authenticator.canAuthenticate() else {
            // The passcode was removed from the device after the lock was turned on (which itself needs
            // the passcode). There is nothing left to ask for, and the user must not be shut out of
            // their own log: the lock is switched off.
            store(false)
            state = .unlocked
            return
        }
        generation += 1
        let attempt = generation
        state = .authenticating
        let success = await authenticator.authenticate(reason: AppLockCopy.unlockReason)
        // Went to the background while the prompt was up: that locked the app again.
        guard attempt == generation, state == .authenticating else { return }
        state = success ? .unlocked : .locked
    }

    // MARK: - The setting

    /// Turn the lock on or off from Settings. Both directions ask the device owner first: turning it on
    /// proves that unlocking works on this device (and is when iOS asks for the Face ID permission),
    /// turning it off must not be possible for someone who merely found the app open.
    /// Returns the setting afterwards.
    @discardableResult
    func setEnabled(_ enabled: Bool) async -> Bool {
        guard enabled != isEnabled else { return isEnabled }
        guard authenticator.canAuthenticate() else { return isEnabled }
        let reason = enabled ? AppLockCopy.enableReason : AppLockCopy.disableReason
        guard await authenticator.authenticate(reason: reason) else { return isEnabled }
        store(enabled)
        // The user has just authenticated: the app stays open either way.
        state = .unlocked
        automaticAttemptPending = false
        return isEnabled
    }

    private func store(_ enabled: Bool) {
        isEnabled = enabled
        if persists { defaults.set(enabled, forKey: Self.enabledKey) }
    }
}

#if DEBUG
/// A scripted authenticator for the UI tests (`-uitest-app-lock`): answers from a list, then keeps
/// giving the last answer. Never compiled into the App Store build.
@MainActor
final class ScriptedDeviceAuthenticator: DeviceAuthenticating {
    private var answers: [Bool]
    private(set) var reasons: [String] = []
    var available = true

    init(_ answers: [Bool]) { self.answers = answers }

    func canAuthenticate() -> Bool { available }

    func authenticate(reason: String) async -> Bool {
        reasons.append(reason)
        return answers.count > 1 ? answers.removeFirst() : (answers.first ?? false)
    }
}
#endif
