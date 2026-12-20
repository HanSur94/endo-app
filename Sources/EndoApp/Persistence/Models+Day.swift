// The calendar day of a row, for views that read the models directly (issue #36). A row's day is its
// day key; `localDay` is that day as a date in the device's CURRENT time zone, so it formats and
// compares correctly wherever the row was written. Never bucket by the stored instant itself.
import Foundation

extension CurrentSchema.DayEntry {
    /// The row's day key (a row written by 1.1.0 and not yet backfilled falls back to its instant).
    var resolvedDayKey: String { DayKey.resolve(dayKey, fallback: date) }
    /// Local midnight of the row's day in the current time zone.
    var localDay: Date { DayKey.date(for: resolvedDayKey) ?? date }
}

extension CurrentSchema.BleedingEvent {
    var resolvedDayKey: String { DayKey.resolve(dayKey, fallback: occurredAt) }
    var localDay: Date { DayKey.date(for: resolvedDayKey) ?? occurredAt }
}
