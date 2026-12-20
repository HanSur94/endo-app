// The calendar day a log entry belongs to, as a time-zone-free key (issue #36).
//
// A day used to be stored only as "the instant of local midnight". That instant belongs to a different
// calendar day once the device is in another time zone, so days shifted after travelling. The key
// `yyyy-MM-dd` is the day the user meant when they logged it, and it never changes afterwards.
//
// Keys are always Gregorian (ISO 8601 dates), whatever calendar the device is set to, and they sort
// as text in date order.
import Foundation

enum DayKey {

    /// A Gregorian calendar in `timeZone`. Day keys are built with this, never with the device calendar.
    static func gregorian(in timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// The key of the calendar day `date` falls on in `calendar`'s time zone.
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let parts = gregorian(in: calendar.timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The start of the day `key` names, in `calendar`'s time zone. `nil` for anything that is not a
    /// real `yyyy-MM-dd` date (2026-02-31, text, a wrong length).
    static func date(for key: String, calendar: Calendar = .current) -> Date? {
        let fields = key.split(separator: "-", omittingEmptySubsequences: false)
        guard key.count == 10, fields.count == 3,
              let year = Int(fields[0]), let month = Int(fields[1]), let day = Int(fields[2]) else { return nil }
        let gregorian = gregorian(in: calendar.timeZone)
        guard let date = gregorian.date(from: DateComponents(year: year, month: month, day: day)),
              self.key(for: date, calendar: calendar) == key else { return nil }
        return gregorian.startOfDay(for: date)
    }

    /// The key `days` calendar days after `key` (before it for a negative number). `nil` for a bad key.
    static func key(_ key: String, addingDays days: Int) -> String? {
        let utc = gregorian(in: TimeZone(identifier: "UTC")!)
        guard let date = date(for: key, calendar: utc),
              let moved = utc.date(byAdding: .day, value: days, to: date) else { return nil }
        return self.key(for: moved, calendar: utc)
    }

    /// The stored key if there is one, else the day the stored instant falls on in `calendar`. Rows
    /// written by 1.1.0 (or synced from a device still on it) carry no key yet.
    static func resolve(_ stored: String?, fallback date: Date, calendar: Calendar = .current) -> String {
        if let stored, stored.count == 10 { return stored }
        return key(for: date, calendar: calendar)
    }
}
