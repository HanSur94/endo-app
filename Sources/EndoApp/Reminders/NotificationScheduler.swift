// Requirement: CHCK-02 — opt-in, fatigue-aware local reminders (D-17/18/19/20).
//
// Local notifications via `UNUserNotificationCenter` ONLY (D-17) — no server/push, matching the
// no-backend, privacy-first constraint. The scheduler sits behind a PROTOCOL (mirroring the
// `Repository` seam) so the fatigue DECISIONS are pure, unit-testable functions and the system calls
// are a thin, mockable shell — XCUITest cannot assert system notifications, so the logic must be
// reachable without the notification center.
//
// This LOCAL reminder scheduler needs NO entitlement of its own: local notifications via
// `UNUserNotificationCenter` require neither `aps-environment` nor Background Modes. Phase 4 DID add
// both `aps-environment` (EndoApp.entitlements) and `UIBackgroundModes: remote-notification`
// (Info.plist) — but those exist solely for CloudKit silent push-sync and are UNRELATED to this
// scheduler. The local reminder path here continues to work whether or not CloudKit/push is configured.
//
// Copy posture (D-21): reminder copy is GENTLE and NON-COERCIVE — no streaks, no guilt. Audited by
// CopyAuditTests (incl. the "her" substring guard — the body avoids "here's").
import Foundation
import UserNotifications

// MARK: - Copy constants (D-21, gentle/non-coercive — audited by CopyAuditTests)

/// User-facing reminder copy. Kept here as constants so CopyAuditTests can read the exact strings.
enum ReminderCopy {
    /// The notification title. Plain, non-diagnostic, non-coercive.
    static let title = String(localized: "Daily check-in")
    /// The notification body. Gentle framing — no streak/guilt pressure (D-21). Worded to avoid the
    /// "her" substring (e.g. "here's") so it passes the forbiddenGenderedTokens audit.
    static let body = String(localized: "Whenever you have a moment, your daily check-in is ready.")

    /// Everything CopyAuditTests audits for forbidden verbs/gendered tokens.
    static var auditableStrings: [String] { [title, body] }
}

// MARK: - Protocol seam (mirrors the Repository seam — testable/mockable)

/// The notification-scheduling seam (D-17). `@MainActor` because `UNUserNotificationCenter` and the
/// UI that drives it are main-actor-bound; the concrete impl wraps the system center, the mock
/// records calls, and the pure decision logic lives in free functions below.
@MainActor
protocol NotificationScheduler {
    /// Request notification authorization JIT — only on first enable (D-20).
    func requestAuthorization() async -> Bool
    /// The current authorization status (drives the denied-state UI, D-20).
    func authorizationStatus() async -> UNAuthorizationStatus
    /// Replace all pending daily reminders with one repeating request per non-quiet time (D-19a).
    func reschedule(times: [DateComponents], quietHours: QuietHours?) async
    /// Suppress TODAY's reminder once the day is logged (auto-suppress, D-19b). Records a date marker
    /// the delegate consults at delivery — the REPEATING registration is left intact so it fires again
    /// tomorrow (CR-01: never remove the repeating request, which would delete it permanently).
    func cancelToday() async
    /// Cancel every pending reminder (e.g. the master toggle turned off).
    func cancelAll() async
}

// MARK: - QuietHours window
//
// DEVIATION (Rule 1/3, documented in SUMMARY): the plan specified the quiet-hours window as
// `ClosedRange<DateComponents>`, but a MIDNIGHT-CROSSING window (e.g. 22:00–07:00, D-19a / RESEARCH
// Open Question 2) has start > end, which TRAPS the `ClosedRange` invariant (`lowerBound <= upperBound`)
// — even `ClosedRange(uncheckedBounds:)` traps in this toolchain. `ClosedRange` therefore cannot
// represent the locked requirement. We use a tiny `Sendable` value type instead: it carries the literal
// `start`/`end` clock times and lets `isInQuietHours` handle the wrap. This is the foundation plan; no
// downstream plan has consumed the old type yet.

/// A quiet-hours window expressed as literal start/end clock times (hour/minute). Supports both a
/// same-day window (start <= end) and a midnight-crossing one (start > end, e.g. 22:00–07:00).
struct QuietHours: Sendable, Equatable {
    /// The window's start time (inclusive).
    var start: DateComponents
    /// The window's end time (inclusive).
    var end: DateComponents

    init(start: DateComponents, end: DateComponents) {
        self.start = start
        self.end = end
    }
}

// MARK: - Pure decision logic (unit-tested — NO UNUserNotificationCenter)

/// The stable identifier namespace for the app's daily reminders.
private let reminderIdentifierPrefix = "endo.reminder."

/// Whether a candidate reminder `time` falls inside the user's `quietHours` window (D-19a).
///
/// Handles BOTH a same-day window (e.g. 13:00–14:00, start <= end) AND a MIDNIGHT-CROSSING window
/// (e.g. 22:00–07:00, start > end). A `nil` window means "no quiet hours" ⇒ never quiet. Comparison is
/// on minutes-of-day; bounds are inclusive.
func isInQuietHours(_ time: DateComponents, quietHours: QuietHours?) -> Bool {
    guard let quietHours else { return false }
    let t = minutesOfDay(time)
    let lo = minutesOfDay(quietHours.start)
    let hi = minutesOfDay(quietHours.end)
    if lo <= hi {
        // Same-day window: quiet when lo <= t <= hi.
        return t >= lo && t <= hi
    } else {
        // Midnight-crossing window (e.g. 22:00–07:00): quiet when t >= lo OR t <= hi.
        return t >= lo || t <= hi
    }
}

/// Whether the daily reminder should fire TODAY (D-19b auto-suppress). Returns `false` when the user
/// has already logged today (so we never nag a day that's done); `true` otherwise.
func shouldFireToday(lastLoggedDay: Date?, now: Date) -> Bool {
    guard let lastLoggedDay else { return true }   // never logged ⇒ fire
    return !Calendar.current.isDate(lastLoggedDay, inSameDayAs: now)
}

/// Minutes since midnight for a `DateComponents` (hour/minute). Missing components count as 0.
private func minutesOfDay(_ components: DateComponents) -> Int {
    (components.hour ?? 0) * 60 + (components.minute ?? 0)
}

// MARK: - Today-suppression marker (D-19b — suppress today WITHOUT killing the repeating registration)
//
// CR-01: removing a pending `UNCalendarNotificationTrigger(repeats: true)` deletes it FOREVER — there
// is no per-occurrence cancellation in `UNUserNotificationCenter`. To "suppress today only" we instead
// record today's date in a tiny UserDefaults marker and consult it at DELIVERY time (`willPresent`),
// dropping today's banner via `shouldFireToday(...)`. The repeating trigger stays registered, so it
// fires again tomorrow on its own. The marker is a non-sensitive local date stamp (NOT a health
// record) and lives in UserDefaults alongside `ReminderSettings`, never in the synced store.

/// A UserDefaults-backed marker of the last calendar day the user completed a check-in. Read at
/// notification delivery to suppress today's reminder; never written to the synced/health store.
///
/// Not `Sendable` (it wraps a non-Sendable `UserDefaults`); it is only ever constructed and read
/// synchronously where it is used (the scheduler stamps it, the delegate reads it in `willPresent`),
/// never passed across a concurrency boundary as a value.
struct ReminderSuppressionStore {
    private let defaults: UserDefaults
    private let key = "reminders.lastLoggedDay"   // device-pref namespace (mirrors ReminderSettings)

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// The last day a check-in was recorded, or `nil` if never (or never suppressed yet).
    var lastLoggedDay: Date? {
        get {
            let raw = defaults.double(forKey: key)
            return raw == 0 ? nil : Date(timeIntervalSince1970: raw)
        }
        nonmutating set {
            if let newValue {
                defaults.set(newValue.timeIntervalSince1970, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
    }

    /// Whether a reminder delivered `now` should be presented (false ⇒ suppress today's banner).
    func shouldPresent(now: Date = .now) -> Bool {
        shouldFireToday(lastLoggedDay: lastLoggedDay, now: now)
    }
}

// MARK: - System implementation (the thin, untested shell)

/// Concrete `NotificationScheduler` over `UNUserNotificationCenter.current()`. The pure decisions
/// above keep this layer thin: it only translates decisions into UN requests.
struct SystemNotificationScheduler: NotificationScheduler {
    private var center: UNUserNotificationCenter { .current() }
    /// The today-suppression marker (CR-01). `cancelToday()` stamps it; the delegate reads it at
    /// delivery to drop today's banner without deleting the repeating registration.
    private let suppressionStore = ReminderSuppressionStore()

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func reschedule(times: [DateComponents], quietHours: QuietHours?) async {
        // Replace all pending daily reminders, then re-add one repeating request per non-quiet time.
        center.removeAllPendingNotificationRequests()
        let content = UNMutableNotificationContent()
        content.title = ReminderCopy.title
        content.body = ReminderCopy.body
        content.userInfo = ["deepLink": "checkin"]   // D-16: tap deep-links into the check-in sheet

        var index = 0
        for time in times where !isInQuietHours(time, quietHours: quietHours) {
            let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
            let request = UNNotificationRequest(
                identifier: "\(reminderIdentifierPrefix)\(index)",
                content: content, trigger: trigger)
            try? await center.add(request)
            index += 1
        }
    }

    func cancelToday() async {
        // CR-01: do NOT removePendingNotificationRequests here — those are REPEATING
        // `UNCalendarNotificationTrigger`s, and removing one deletes it forever (no per-occurrence
        // cancel exists). Instead record today's date so the delegate's `willPresent` drops today's
        // banner via `shouldFireToday(...)` while the repeating registration stays intact and fires
        // again tomorrow on its own (D-19b). Also clear any reminder ALREADY delivered today so a
        // banner sitting in Notification Center is dismissed once the day is logged.
        suppressionStore.lastLoggedDay = Date()
        let delivered = await center.deliveredNotifications()
        let ids = delivered.map(\.request.identifier).filter { $0.hasPrefix(reminderIdentifierPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func cancelAll() async {
        center.removeAllPendingNotificationRequests()
    }
}

// MARK: - Mock (test double — no system calls)

/// A `NotificationScheduler` test double that RECORDS calls instead of touching the system center.
final class MockNotificationScheduler: NotificationScheduler {
    /// The authorization result `requestAuthorization()` returns (test-configurable).
    var authorizationToReturn = true
    /// The status `authorizationStatus()` returns (test-configurable).
    var statusToReturn: UNAuthorizationStatus = .authorized

    private(set) var requestAuthorizationCallCount = 0
    private(set) var rescheduleCalls: [(times: [DateComponents], quietHours: QuietHours?)] = []
    private(set) var cancelTodayCallCount = 0
    private(set) var cancelAllCallCount = 0

    func requestAuthorization() async -> Bool {
        requestAuthorizationCallCount += 1
        return authorizationToReturn
    }

    func authorizationStatus() async -> UNAuthorizationStatus { statusToReturn }

    func reschedule(times: [DateComponents], quietHours: QuietHours?) async {
        rescheduleCalls.append((times, quietHours))
    }

    func cancelToday() async { cancelTodayCallCount += 1 }
    func cancelAll() async { cancelAllCallCount += 1 }
}
