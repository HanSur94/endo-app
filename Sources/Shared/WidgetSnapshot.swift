// What the Home Screen widget knows (issue #46). Compiled into the app AND the widget extension.
//
// The widget never opens the user's log. The store stays in the app's own container; the app writes the
// two values below into a file in the shared App Group container, and the widget reads only that file.
//
//   • the day that was logged last, as a day key (`yyyy-MM-dd`)
//   • how many days in a row were logged up to and including that day
//
// Nothing about symptoms, bleeding or any other entry, and no setting. Whenever the widget must not say
// anything (no consent, the app lock is on, nothing logged) there is no file at all, and the widget
// shows the neutral "Log today": it cannot tell those cases apart, and neither can anyone looking at it.
import Foundation

struct WidgetSnapshot: Codable, Equatable, Sendable {
    /// The last logged calendar day.
    let lastLoggedDayKey: String
    /// The length of the run of logged days that ENDS on `lastLoggedDayKey`. At least 1.
    let runLength: Int

    /// What the widget shows on one calendar day.
    struct Day: Equatable, Sendable {
        let isLogged: Bool
        /// The current run, by the app's rule (`LoggingProgress.currentStreak`).
        let streak: Int
    }

    /// The state on the day `date` falls on in `calendar`. Derived from the day key, so it stays right
    /// after midnight without the app having run: a day is not missed until it is over, so the run
    /// still stands on the day after the last logged one and is 0 from the day after that.
    func day(on date: Date, calendar: Calendar = .current) -> Day {
        guard runLength > 0, let daysSince = daysSinceLastLog(on: date, calendar: calendar) else {
            return Day(isLogged: false, streak: 0)
        }
        if daysSince >= 0 {
            return Day(isLogged: daysSince == 0, streak: daysSince <= 1 ? runLength : 0)
        }
        // The last logged day is still ahead: the device moved to a time zone where it is the day
        // before. The app does not count days after today; what is left of the run ends today.
        let upToToday = max(runLength + daysSince, 0)
        return Day(isLogged: upToToday > 0, streak: upToToday)
    }

    /// Calendar days from the last logged day to `date`; negative when it lies ahead, `nil` for a key
    /// that is not a date.
    private func daysSinceLastLog(on date: Date, calendar: Calendar) -> Int? {
        let utc = DayKey.gregorian(in: TimeZone(identifier: "UTC")!)
        guard let last = DayKey.date(for: lastLoggedDayKey, calendar: utc),
              let today = DayKey.date(for: DayKey.key(for: date, calendar: calendar), calendar: utc) else { return nil }
        return utc.dateComponents([.day], from: last, to: today).day
    }
}

// MARK: - The file in the App Group container

struct WidgetSnapshotStore: Sendable {
    static let appGroup = "group.app.openendo.ios"
    static let fileName = "widget-snapshot.json"

    /// `nil` when the App Group container is not available (an unsigned build): nothing is written then,
    /// and the widget stays neutral.
    let directory: URL?

    static var shared: WidgetSnapshotStore {
        WidgetSnapshotStore(directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup))
    }

    private var file: URL? { directory?.appending(path: Self.fileName) }

    func read() -> WidgetSnapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Replace the file; `nil` removes it.
    func write(_ snapshot: WidgetSnapshot?) {
        guard var file else { return }
        guard let snapshot, let data = try? JSONEncoder().encode(snapshot) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        // Readable after the first unlock, like the stores: the widget is drawn while the phone is locked.
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // Rebuilt at every launch, so it has no place in a device backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
    }
}

// MARK: - When the widget changes by itself

enum WidgetSchedule {
    static let kind = "app.openendo.ios.widget.today"

    /// The moments the widget has to be drawn anew without the app: now, the next midnight (today is
    /// open again) and the one after it (the run has ended). After that nothing changes any more.
    static func dates(from now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return [now] + (1...2).compactMap { offset in
            // Start of day once more: in some zones a day with a clock change does not begin at 0:00.
            calendar.date(byAdding: .day, value: offset, to: today).map { calendar.startOfDay(for: $0) }
        }
    }
}

// MARK: - The way back into the app

enum WidgetLink {
    /// What a tap on the widget opens. Only the widget sends it (`widgetURL` always goes to the
    /// widget's own app); the scheme is deliberately not registered, so no other app can use it.
    static let checkIn = URL(string: "openendo://checkin")!

    static func opensCheckIn(_ url: URL) -> Bool { url == checkIn }
}

// MARK: - Copy

/// Everything the widget says. It can be seen without unlocking the phone, so: no symptoms, no health
/// words. The texts live here, not in the extension, because `scripts/l10n-sync.sh` collects the app
/// target's strings; both targets carry the same string catalog.
enum WidgetCopy {
    static let logToday = String(localized: "Log today")
    static let todayDone = String(localized: "Today is logged.")
    static func streakLine(_ days: Int) -> String {
        days == 1 ? String(localized: "1 day in a row") : String(localized: "\(days) days in a row")
    }
    static let galleryDescription = String(localized:
        "Shows whether today is logged and how many days in a row you have logged. A tap opens the check-in.")
    /// Shown in Settings under the app-lock switch.
    static let lockNote = String(localized:
        "While the lock is on, the Home Screen widget only shows \u{201C}Log today\u{201D}.")

    static var auditableStrings: [String] {
        [logToday, todayDone, streakLine(1), streakLine(7), galleryDescription, lockNote]
    }
}
