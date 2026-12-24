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

// MARK: - The reminder's actions (issue #46)

/// The category of the daily reminder. "Log now" opens the app on the check-in. (Tapping the reminder
/// itself does the same; the action makes that visible on a long press and on the Lock Screen.) "Same as
/// yesterday" copies yesterday's medication, sleep and activity to today without opening the app
/// (`QuickLog.copyYesterday`); it writes to the log, so iOS asks for the device to be unlocked first.
/// Neither carries any health data, like the reminder.
enum ReminderCategory {
    static let identifier = "checkin.reminder"
    static let logNowAction = "checkin.logNow"
    static let sameAsYesterdayAction = "checkin.sameAsYesterday"

    static func make() -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: identifier,
            actions: [
                UNNotificationAction(
                    identifier: logNowAction, title: QuickLogCopy.reminderAction, options: [.foreground]),
                UNNotificationAction(
                    identifier: sameAsYesterdayAction, title: CheckInCopy.sameAsYesterday,
                    options: [.authenticationRequired]),
            ],
            intentIdentifiers: [])
    }

    /// Whether a response to a notification opens the check-in: a tap on the reminder or its "Log now"
    /// action, not a swipe-away, and only for the reminder (`deepLink`).
    static func opensCheckIn(actionIdentifier: String, deepLink: String?) -> Bool {
        guard deepLink == "checkin" else { return false }
        return actionIdentifier == UNNotificationDefaultActionIdentifier || actionIdentifier == logNowAction
    }

    /// Whether a response is the reminder's "Same as yesterday" action.
    static func copiesYesterday(actionIdentifier: String, deepLink: String?) -> Bool {
        deepLink == "checkin" && actionIdentifier == sameAsYesterdayAction
    }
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
    /// Replace all pending reminders with one request per reminder time for each of the coming days
    /// (issue #37). Times inside quiet hours are left out; so are today's when today is already logged.
    /// The app calls this again whenever it comes to the foreground, which keeps the days filled up.
    func reschedule(times: [DateComponents], quietHours: QuietHours?) async
    /// Today is logged: remove today's pending reminders and any already delivered (D-19b). Tomorrow's
    /// are separate requests and stay.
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

// MARK: - The plan: one request per reminder time and day (issue #37)
//
// A repeating trigger cannot skip one occurrence, and the check "already logged today" used to live
// in `willPresent`, which the system only calls while the app is in the foreground. So the reminder
// fired anyway on a day that was already logged. Instead, each reminder is its own non-repeating
// request with the day in its identifier; logging a day removes that day's requests.
//
// The requests cover the next `reminderHorizonDays` days and are renewed whenever the app comes to the
// foreground. Somebody who does not open the app for that long gets no further reminders until they do.

/// How many days ahead reminders are scheduled.
let reminderHorizonDays = 14
/// iOS keeps at most 64 pending local notifications per app; stay below it.
let reminderRequestLimit = 60

/// One reminder to schedule: a stable identifier that names its day, and the moment it fires.
struct PlannedReminder: Equatable, Sendable {
    let identifier: String
    /// Year, month, day, hour and minute.
    let fireDate: DateComponents
}

/// The identifier prefix of every reminder planned for `day`.
func reminderIdentifierPrefix(for day: Date, calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: day)
    return String(format: "%@%04d%02d%02d.", reminderIdentifierPrefix, c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

/// Which reminders should be pending, as of `now`. Pure: no notification center.
///
/// - Times inside quiet hours are never planned.
/// - Today's times that have already passed are not planned.
/// - Today is left out entirely when it has been logged (`lastLoggedDay` is today).
/// - Earliest first, capped at `limit` requests.
func plannedReminders(
    times: [DateComponents],
    quietHours: QuietHours?,
    now: Date,
    lastLoggedDay: Date?,
    calendar: Calendar = .current,
    horizonDays: Int = reminderHorizonDays,
    limit: Int = reminderRequestLimit
) -> [PlannedReminder] {
    let allowed = times
        .filter { !isInQuietHours($0, quietHours: quietHours) }
        .sorted { minutesOfDay($0) < minutesOfDay($1) }
    guard !allowed.isEmpty else { return [] }
    let today = calendar.startOfDay(for: now)
    let loggedToday = lastLoggedDay.map { calendar.isDate($0, inSameDayAs: now) } ?? false

    var planned: [PlannedReminder] = []
    for offset in 0..<max(horizonDays, 0) {
        if offset == 0 && loggedToday { continue }
        guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
        let prefix = reminderIdentifierPrefix(for: day, calendar: calendar)
        for (index, time) in allowed.enumerated() {
            var parts = calendar.dateComponents([.year, .month, .day], from: day)
            parts.hour = time.hour ?? 0
            parts.minute = time.minute ?? 0
            guard let fire = calendar.date(from: parts), fire > now else { continue }
            planned.append(PlannedReminder(identifier: "\(prefix)\(index)", fireDate: parts))
            if planned.count >= limit { return planned }
        }
    }
    return planned
}

// MARK: - Today-logged marker
//
// The day of the last log, kept in UserDefaults next to `ReminderSettings` (a date stamp, not a health
// record, never in the synced store). The plan above leaves today out when it says today; the delegate
// also reads it so a reminder delivered while the app is open on a logged day shows no banner.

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
    /// The today-logged marker. `cancelToday()` stamps it; `reschedule` leaves today out when it is set.
    private let suppressionStore = ReminderSuppressionStore()

    func requestAuthorization() async -> Bool {
        // No badge: the app never sets one (issue #37).
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func reschedule(times: [DateComponents], quietHours: QuietHours?) async {
        // Replace everything pending (this also clears the repeating requests of earlier versions).
        center.removeAllPendingNotificationRequests()
        let content = UNMutableNotificationContent()
        content.title = ReminderCopy.title
        content.body = ReminderCopy.body
        content.userInfo = ["deepLink": "checkin"]   // D-16: tap deep-links into the check-in sheet
        content.categoryIdentifier = ReminderCategory.identifier   // adds the "Log now" action (#46)

        let plan = plannedReminders(
            times: times, quietHours: quietHours, now: Date(),
            lastLoggedDay: suppressionStore.lastLoggedDay)
        for reminder in plan {
            let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.fireDate, repeats: false)
            try? await center.add(UNNotificationRequest(
                identifier: reminder.identifier, content: content, trigger: trigger))
        }
    }

    func cancelToday() async {
        // Each day has its own requests, so today's can be removed without touching tomorrow's.
        suppressionStore.lastLoggedDay = Date()
        let todayPrefix = reminderIdentifierPrefix(for: Date())
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.hasPrefix(todayPrefix) })
        // A reminder already sitting in Notification Center is dismissed once the day is logged.
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        center.removeDeliveredNotifications(
            withIdentifiers: delivered.filter { $0.hasPrefix(reminderIdentifierPrefix) })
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
