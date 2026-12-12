// Quick 261212-dar — "which day is completed" + streaks: the pure `LoggingProgress` math and the
// month-grid layout. No store, no rendering.
import Testing
import Foundation
@testable import EndoApp

@Suite("Logging progress (completed days + streaks)")
struct LoggingProgressTests {

    /// A fixed Gregorian calendar in a zone WITH daylight saving, Monday-first, so the DST tests bite.
    private var berlin: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        cal.firstWeekday = 2
        return cal
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        berlin.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func noEntries_isAllZero() {
        let progress = LoggingProgress(dates: [], today: day(2026, 12, 12), calendar: berlin)
        #expect(progress == .empty)
        #expect(progress.totalDays == 0)
        #expect(progress.currentStreak == 0)
        #expect(progress.longestStreak == 0)
        #expect(!progress.loggedToday)
    }

    @Test func todayOnly_isARunOfOne() {
        let progress = LoggingProgress(dates: [day(2026, 12, 12, hour: 8)], today: day(2026, 12, 12, hour: 21), calendar: berlin)
        #expect(progress.currentStreak == 1)
        #expect(progress.longestStreak == 1)
        #expect(progress.loggedToday)
    }

    // A day is not missed until it is over: yesterday's run still stands while today is open.
    @Test func openToday_keepsYesterdaysRun() {
        let dates = [day(2026, 12, 9), day(2026, 12, 10), day(2026, 12, 11)]
        let progress = LoggingProgress(dates: dates, today: day(2026, 12, 12, hour: 7), calendar: berlin)
        #expect(progress.currentStreak == 3)
        #expect(!progress.loggedToday)
    }

    // Once a whole day has gone by unlogged, the current run is 0 — the longest run is kept.
    @Test func aSkippedDay_endsTheCurrentRun_butNotTheLongest() {
        let dates = [day(2026, 12, 7), day(2026, 12, 8), day(2026, 12, 9), day(2026, 12, 10)]
        let progress = LoggingProgress(dates: dates, today: day(2026, 12, 12), calendar: berlin)
        #expect(progress.currentStreak == 0)
        #expect(progress.longestStreak == 4)
        #expect(progress.totalDays == 4)
    }

    @Test func longestRun_isFoundAnywhereInTheHistory() {
        let dates = [
            day(2026, 11, 1), day(2026, 11, 2), day(2026, 11, 3), day(2026, 11, 4), day(2026, 11, 5),  // 5
            day(2026, 11, 20),                                                                             // 1
            day(2026, 12, 11), day(2026, 12, 12),                                                          // 2 (current)
        ]
        let progress = LoggingProgress(dates: dates.shuffled(), today: day(2026, 12, 12), calendar: berlin)
        #expect(progress.currentStreak == 2)
        #expect(progress.longestStreak == 5)
        #expect(progress.totalDays == 8)
    }

    // CloudKit cannot enforce uniqueness: two anchors on one day are still ONE logged day.
    @Test func duplicateAnchorsOnOneDay_countOnce() {
        let dates = [day(2026, 12, 11, hour: 8), day(2026, 12, 11, hour: 22), day(2026, 12, 12, hour: 9), day(2026, 12, 12, hour: 9)]
        let progress = LoggingProgress(dates: dates, today: day(2026, 12, 12, hour: 23), calendar: berlin)
        #expect(progress.totalDays == 2)
        #expect(progress.currentStreak == 2)
    }

    // A clock that was once set forward must not hand out a run.
    @Test func futureDates_areIgnored() {
        let dates = [day(2026, 12, 12), day(2026, 12, 13), day(2026, 12, 14)]
        let progress = LoggingProgress(dates: dates, today: day(2026, 12, 12), calendar: berlin)
        #expect(progress.totalDays == 1)
        #expect(progress.currentStreak == 1)
        #expect(progress.longestStreak == 1)
        #expect(!progress.isLogged(day(2026, 12, 13), calendar: berlin))
    }

    // Europe/Berlin leaves summer time on 2026-10-25 (a 25-hour day) and enters it on 2026-03-29
    // (a 23-hour day). A run across either must neither break nor double.
    @Test func runsSurviveDaylightSavingChanges() {
        let autumn = (23...27).map { day(2026, 10, $0, hour: 1) }
        #expect(LoggingProgress(dates: autumn, today: day(2026, 10, 27), calendar: berlin).currentStreak == 5)

        let spring = (27...31).map { day(2026, 3, $0, hour: 23) }
        #expect(LoggingProgress(dates: spring, today: day(2026, 3, 31, hour: 23), calendar: berlin).longestStreak == 5)
    }

    @Test func runsCrossMonthAndYearBoundaries() {
        let dates = [day(2026, 12, 30), day(2026, 12, 31), day(2027, 1, 1), day(2027, 1, 2)]
        let progress = LoggingProgress(dates: dates, today: day(2027, 1, 2), calendar: berlin)
        #expect(progress.currentStreak == 4)
    }

    @Test func isLogged_matchesAnyTimeOfTheDay() {
        let progress = LoggingProgress(dates: [day(2026, 12, 10, hour: 3)], today: day(2026, 12, 12), calendar: berlin)
        #expect(progress.isLogged(day(2026, 12, 10, hour: 23), calendar: berlin))
        #expect(!progress.isLogged(day(2026, 12, 11), calendar: berlin))
    }

    // MARK: - Month grid

    // December 2026 starts on a Tuesday: Monday-first puts one empty cell before it, Sunday-first two.
    @Test func monthGrid_padsToTheFirstWeekday() {
        let cells = MonthGrid.cells(for: day(2026, 12, 15), calendar: berlin)
        #expect(cells.count == 1 + 31)
        #expect(cells.first! == nil)
        #expect(cells[1] == berlin.startOfDay(for: day(2026, 12, 1)))
        #expect(cells.last! == berlin.startOfDay(for: day(2026, 12, 31)))

        var sundayFirst = berlin
        sundayFirst.firstWeekday = 1
        #expect(MonthGrid.cells(for: day(2026, 12, 15), calendar: sundayFirst).prefix(while: { $0 == nil }).count == 2)
    }

    @Test func monthGrid_februaryHas28or29Days() {
        #expect(MonthGrid.cells(for: day(2027, 2, 10), calendar: berlin).compactMap { $0 }.count == 28)
        #expect(MonthGrid.cells(for: day(2028, 2, 10), calendar: berlin).compactMap { $0 }.count == 29)
    }

    @Test func weekdaySymbols_startAtTheCalendarsFirstWeekday() {
        var english = berlin
        english.locale = Locale(identifier: "en_US_POSIX")
        #expect(MonthGrid.weekdaySymbols(calendar: english) == ["M", "T", "W", "T", "F", "S", "S"])
        english.firstWeekday = 1
        #expect(MonthGrid.weekdaySymbols(calendar: english) == ["S", "M", "T", "W", "T", "F", "S"])
    }

    @Test func dayIdentifier_isStableAndPadded() {
        #expect(MonthGrid.identifier(for: day(2027, 1, 5), calendar: berlin) == "2027-01-05")
    }
}
