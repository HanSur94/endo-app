// EndoApp (:app) — "which day is completed" and runs of logged days. Kotlin port of the iOS
// `LoggingProgress` (Sources/EndoApp/Domain/LoggingProgress.swift), behaviour for behaviour.
//
// WHAT COUNTS AS A COMPLETED DAY: a calendar day that carries a `DayEntry` anchor — the row the daily
// check-in ("Done", even when empty) and the day editor (Save) write, and the one "Delete this day"
// removes. A Health Connect import never writes a `DayEntry`, so an import alone never completes a day.
//
// NOTHING IS STORED: runs and totals are derived from the anchors at read time, so they follow a
// deleted day and an import without bookkeeping that could drift.
//
// CALENDAR DAYS ONLY: a day is a `LocalDate`; the day before is `minusDays(1)`. No instant and no time
// zone is involved, so a daylight-saving change cannot break or double a run.
package com.endoapp.app.domain

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth

/** The logged-day set plus the runs derived from it, relative to one "today". */
data class LoggingProgress private constructor(
    /** Every logged calendar day, today or earlier. */
    val loggedDays: Set<LocalDate>,
    /** Consecutive logged days ending today — or ending yesterday while today is still open. A day is
     *  not "missed" until it is over, so the run does not drop to 0 each midnight. */
    val currentStreak: Int,
    /** The longest run of consecutive logged days ever. Never smaller than [currentStreak]. */
    val longestStreak: Int,
    /** Whether today already carries an anchor. */
    val loggedToday: Boolean,
) {
    /** The number of distinct logged days. */
    val totalDays: Int get() = loggedDays.size

    /** Whether [day] is logged. */
    fun isLogged(day: LocalDate): Boolean = day in loggedDays

    companion object {
        val empty = LoggingProgress(emptySet(), 0, 0, false)

        /**
         * @param epochDays the `DayEntry.epochDay` values, in any order, duplicates allowed.
         * @param today the reference day. A day after [today] is ignored — a clock that was set forward
         *   once must not hand out a run.
         */
        fun of(epochDays: Collection<Long>, today: LocalDate): LoggingProgress {
            val days = epochDays.map(LocalDate::ofEpochDay).filter { !it.isAfter(today) }.toSet()

            // Current run: walk back from today, or from yesterday while today is still open.
            val loggedToday = today in days
            var current = 0
            var cursor = if (loggedToday) today else today.minusDays(1)
            while (cursor in days) {
                current += 1
                cursor = cursor.minusDays(1)
            }

            // Longest run: one pass over the sorted days.
            var longest = 0
            var run = 0
            var last: LocalDate? = null
            for (day in days.sorted()) {
                run = if (last != null && day.minusDays(1) == last) run + 1 else 1
                longest = maxOf(longest, run)
                last = day
            }
            return LoggingProgress(days, current, maxOf(longest, current), loggedToday)
        }
    }
}

/** Month grid math for the logged-days calendar (iOS `MonthGrid`). Pure. */
object MonthGrid {
    /**
     * The month's days laid out in rows of seven, with leading `null`s so the first day sits under its
     * weekday (respecting [firstDayOfWeek]). No trailing padding.
     */
    fun cells(month: YearMonth, firstDayOfWeek: DayOfWeek): List<LocalDate?> {
        val first = month.atDay(1)
        val leading = (first.dayOfWeek.value - firstDayOfWeek.value + 7) % 7
        return List<LocalDate?>(leading) { null } + (1..month.lengthOfMonth()).map { month.atDay(it) }
    }

    /** The seven weekdays, starting at [firstDayOfWeek]. */
    fun weekdays(firstDayOfWeek: DayOfWeek): List<DayOfWeek> = (0L..6L).map { firstDayOfWeek.plus(it) }

    /** The last seven days ending at [today], oldest first (the Home week strip). */
    fun lastSevenDays(today: LocalDate): List<LocalDate> = (6L downTo 0L).map { today.minusDays(it) }
}
