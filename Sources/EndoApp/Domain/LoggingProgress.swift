// Quick 261212-dar — "which day is completed" and streaks.
//
// Pure value type: Foundation only — NO `import SwiftData`, NO `import SwiftUI` (portable + testable).
//
// WHAT COUNTS AS A COMPLETED DAY: a calendar day that carries a `DayEntry` anchor. That is the anchor
// the daily check-in ("Done for today", even when empty) and the day editor (Save) already write, and
// the one "Delete this day" removes — so "completed" means exactly "the person opened the day and
// confirmed it". An imported Apple Health sample never writes a `DayEntry`, so an import alone never
// completes a day.
//
// NOTHING IS STORED: streaks and totals are derived from the anchors at read time. They therefore
// follow iCloud sync and a deleted day without any bookkeeping that could drift.
//
// CALENDAR MATH ONLY: days are compared by `Calendar` start-of-day and stepped with
// `date(byAdding: .day, …)`, never by adding 86 400 seconds, so a daylight-saving change does not
// break or double a streak.
import Foundation

/// The logged-day set plus the streaks derived from it, relative to one "today".
struct LoggingProgress: Equatable, Sendable {
    /// Every logged calendar day (start-of-day), today or earlier. Deduplicated.
    let loggedDays: Set<Date>
    /// Consecutive logged days ending today — or ending yesterday while today is still open. A day is
    /// not "missed" until it is over, so the streak does not drop to 0 each midnight.
    let currentStreak: Int
    /// The longest run of consecutive logged days ever. Never smaller than `currentStreak`.
    let longestStreak: Int
    /// Whether today already carries an anchor.
    let loggedToday: Bool

    /// The number of distinct logged days.
    var totalDays: Int { loggedDays.count }

    static let empty = LoggingProgress(loggedDays: [], currentStreak: 0, longestStreak: 0, loggedToday: false)

    private init(loggedDays: Set<Date>, currentStreak: Int, longestStreak: Int, loggedToday: Bool) {
        self.loggedDays = loggedDays
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.loggedToday = loggedToday
    }

    /// - Parameters:
    ///   - dates: the `DayEntry.date` values, in any order, duplicates allowed (CloudKit cannot enforce
    ///     uniqueness, so two devices may each have written an anchor for the same day).
    ///   - today: the reference "now". A date after `today`'s day is ignored — a clock that was set
    ///     forward once must not hand out a streak.
    init(dates: [Date], today: Date = .now, calendar: Calendar = .current) {
        let todayStart = calendar.startOfDay(for: today)
        let days = Set(dates.map { calendar.startOfDay(for: $0) }.filter { $0 <= todayStart })

        func previousDay(_ day: Date) -> Date? {
            calendar.date(byAdding: .day, value: -1, to: day).map { calendar.startOfDay(for: $0) }
        }

        // Current streak: walk back from today, or from yesterday while today is still open.
        let isLoggedToday = days.contains(todayStart)
        var current = 0
        var cursor: Date? = isLoggedToday ? todayStart : previousDay(todayStart)
        while let day = cursor, days.contains(day) {
            current += 1
            cursor = previousDay(day)
        }

        // Longest streak: one pass over the sorted days, extending a run while each day is the
        // calendar day after the one before it.
        var longest = 0
        var run = 0
        var last: Date?
        for day in days.sorted() {
            if let last, previousDay(day) == last {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            last = day
        }

        self.init(loggedDays: days, currentStreak: current,
                  longestStreak: max(longest, current), loggedToday: isLoggedToday)
    }

    /// Whether the calendar day containing `date` is logged.
    func isLogged(_ date: Date, calendar: Calendar = .current) -> Bool {
        loggedDays.contains(calendar.startOfDay(for: date))
    }
}

/// User-facing copy for the progress surfaces (Home week strip, progress screen). Constants so
/// `WellbeingCopyAuditTests` can read the exact strings.
enum ProgressCopy {
    static let weekTitle = "Your week"
    static let screenTitle = "Your progress"
    static let openProgress = "See all days"
    static let currentStreak = "Days in a row"
    static let longestStreak = "Longest run"
    static let totalDays = "Days logged"
    static let calendarTitle = "Logged days"
    static let logged = "logged"
    static let notLogged = "not logged"
    static let today = "today"
    static let todayOpen = "Today is still open."
    static let todayDone = "Today is logged."
    /// The no-pressure note under the streak figures. A streak is a mirror, not a duty.
    static let gentleNote =
        "Rest days are part of it. A run simply picks up again on your next check-in."
    static let avatarTitle = "Your companion"
    static let chooseAvatar = "Choose a companion"
    static let newAvatar = "New companion"

    /// "3 days in a row" / "1 day in a row".
    static func streakLine(_ days: Int) -> String {
        days == 1 ? "1 day in a row" : "\(days) days in a row"
    }

    /// "12 days logged" / "1 day logged".
    static func totalLine(_ days: Int) -> String {
        days == 1 ? "1 day logged" : "\(days) days logged"
    }

    static var auditableStrings: [String] {
        [weekTitle, screenTitle, openProgress, currentStreak, longestStreak, totalDays, calendarTitle,
         logged, notLogged, today, todayOpen, todayDone, gentleNote, avatarTitle, chooseAvatar, newAvatar,
         streakLine(1), streakLine(7), totalLine(1), totalLine(30)]
    }
}
