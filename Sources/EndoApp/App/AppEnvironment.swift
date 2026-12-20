// SwiftUI Environment keys for the services `AppDependencies` builds (D-22 injection seams).
import SwiftUI
import SwiftData

// MARK: - Environment injection

/// Environment key carrying the app's `ConsentStore` (D-22 injection seam).
private struct ConsentStoreKey: EnvironmentKey {
    // Default is a fresh UserDefaults-backed store so previews/tests have a sane value. The store is
    // `@MainActor`-isolated; SwiftUI only ever reads environment values on the main actor, so
    // constructing the default under `assumeIsolated` is safe and satisfies the nonisolated
    // `EnvironmentKey.defaultValue` requirement under Swift 6.
    static var defaultValue: any ConsentStore {
        MainActor.assumeIsolated { UserDefaultsConsentStore() }
    }
}

extension EnvironmentValues {
    /// The injected consent store the gate routes on (ONBD-01).
    var consentStore: any ConsentStore {
        get { self[ConsentStoreKey.self] }
        set { self[ConsentStoreKey.self] = newValue }
    }
}

/// Environment key carrying the app's `TerminologyStore` (ONBD-03 / D-07 injection seam).
private struct TerminologyStoreKey: EnvironmentKey {
    // Same main-actor-safe default pattern as the consent store.
    static var defaultValue: TerminologyStore {
        MainActor.assumeIsolated { TerminologyStore() }
    }
}

extension EnvironmentValues {
    /// The injected terminology store Settings edits and copy reads through (ONBD-03, D-07).
    var terminologyStore: TerminologyStore {
        get { self[TerminologyStoreKey.self] }
        set { self[TerminologyStoreKey.self] = newValue }
    }
}

/// Environment key carrying the app's `NotificationScheduler` (CHCK-02 / D-17 injection seam).
private struct NotificationSchedulerKey: EnvironmentKey {
    // Same main-actor-safe default pattern as the consent store: the scheduler is `@MainActor`-isolated
    // and SwiftUI reads environment values on the main actor, so constructing the default under
    // `assumeIsolated` is safe and satisfies the nonisolated `EnvironmentKey.defaultValue` requirement
    // under Swift 6.
    static var defaultValue: any NotificationScheduler {
        MainActor.assumeIsolated { SystemNotificationScheduler() }
    }
}

extension EnvironmentValues {
    /// The injected notification scheduler the reminders settings section drives (CHCK-02, D-17).
    var notificationScheduler: any NotificationScheduler {
        get { self[NotificationSchedulerKey.self] }
        set { self[NotificationSchedulerKey.self] = newValue }
    }
}

/// Environment key carrying the app's `AccountAvailability` seam (DATA-02/03, D-03 injection seam).
private struct AccountAvailabilityKey: EnvironmentKey {
    // Unlike the consent/terminology/scheduler keys, `AccountAvailability` is `Sendable` (NOT
    // `@MainActor`), so the default does NOT need `MainActor.assumeIsolated` — it constructs directly.
    static let defaultValue: any AccountAvailability = SystemAccountAvailability()
}

extension EnvironmentValues {
    /// The injected account-availability seam SettingsView reads for the iCloud sync status (04-02).
    var accountAvailability: any AccountAvailability {
        get { self[AccountAvailabilityKey.self] }
        set { self[AccountAvailabilityKey.self] = newValue }
    }
}

/// Environment key carrying the app's `HealthImportService` (DATA-05 injection seam, 09-03). Mirrors the
/// `insightsCoordinator` key shape: the connect/rationale/refresh UI reads it to drive authorization +
/// import. The DEFAULT is a benign, consent-disabled service over the `.empty` fixture so previews/tests
/// that do not inject the real service NEVER touch a real `HKHealthStore` (T-09-06) and NEVER persist.
private struct HealthImportServiceKey: EnvironmentKey {
    static let defaultValue = HealthImportService(
        reader: FixtureHealthDataReading(.empty),
        anchorStore: HealthAnchorStore(kv: InMemoryAnchorStore()),
        persist: { _, _, _ in false },
        recompute: {},
        consentGuard: { false })
}

extension EnvironmentValues {
    /// The injected HealthKit import service the connect/rationale/refresh UI drives (DATA-05, 09-03).
    var healthImportService: HealthImportService {
        get { self[HealthImportServiceKey.self] }
        set { self[HealthImportServiceKey.self] = newValue }
    }
}

/// Environment key carrying the test-only deterministic chart-scrub day (Phase 13 E2E seam, T-13-02).
/// The default is `nil` — production-inert by construction: only a DEBUG launch that pairs
/// `-uitest-select-day` with `-uitest-reset` ever injects a value. `Date?` is `Sendable`, so no
/// `MainActor.assumeIsolated` dance is needed (unlike the consent/terminology keys above).
private struct UITestScrubDayKey: EnvironmentKey {
    static let defaultValue: Date? = nil
}

extension EnvironmentValues {
    /// The deterministic chart-scrub selection day for UI tests (Plan 13-03). `nil` on every normal
    /// launch; `InsightTrendChart` reads it in `.onAppear` behind its `allowsSelection` +
    /// `xDomain.contains` guards.
    var uiTestScrubDay: Date? {
        get { self[UITestScrubDayKey.self] }
        set { self[UITestScrubDayKey.self] = newValue }
    }
}

/// Environment key carrying the app lock (issue #42). The default is a lock that is off, so previews
/// and tests that inject nothing are never locked.
private struct AppLockKey: EnvironmentKey {
    static var defaultValue: AppLock {
        MainActor.assumeIsolated { AppLock(enabledOverride: false) }
    }
}

extension EnvironmentValues {
    /// The app lock the Settings switch turns on and off (issue #42).
    var appLock: AppLock {
        get { self[AppLockKey.self] }
        set { self[AppLockKey.self] = newValue }
    }
}
