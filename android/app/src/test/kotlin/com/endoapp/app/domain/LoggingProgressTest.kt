package com.endoapp.app.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth

/**
 * Mirrors the iOS `LoggingProgressTests` case for case (same dates, same expected figures), so the two
 * apps count logged days and runs the same way. Android days are calendar days (`epochDay`), so the
 * iOS "any time of the day" cases reduce to the day itself.
 */
class LoggingProgressTest {

    private fun day(year: Int, month: Int, day: Int): LocalDate = LocalDate.of(year, month, day)
    private fun progress(days: List<LocalDate>, today: LocalDate) = LoggingProgress.of(days.map { it.toEpochDay() }, today)

    @Test
    fun noEntries_isAllZero() {
        val p = progress(emptyList(), day(2026, 12, 12))
        assertEquals(LoggingProgress.empty, p)
        assertEquals(0, p.totalDays)
        assertEquals(0, p.currentStreak)
        assertEquals(0, p.longestStreak)
        assertFalse(p.loggedToday)
    }

    @Test
    fun todayOnly_isARunOfOne() {
        val p = progress(listOf(day(2026, 12, 12)), day(2026, 12, 12))
        assertEquals(1, p.currentStreak)
        assertEquals(1, p.longestStreak)
        assertTrue(p.loggedToday)
    }

    /** A day is not missed until it is over: yesterday's run still stands while today is open. */
    @Test
    fun openToday_keepsYesterdaysRun() {
        val p = progress(listOf(day(2026, 12, 9), day(2026, 12, 10), day(2026, 12, 11)), day(2026, 12, 12))
        assertEquals(3, p.currentStreak)
        assertFalse(p.loggedToday)
    }

    /** Once a whole day has gone by unlogged, the current run is 0 — the longest run is kept. */
    @Test
    fun aSkippedDay_endsTheCurrentRun_butNotTheLongest() {
        val p = progress((7..10).map { day(2026, 12, it) }, day(2026, 12, 12))
        assertEquals(0, p.currentStreak)
        assertEquals(4, p.longestStreak)
        assertEquals(4, p.totalDays)
    }

    @Test
    fun longestRun_isFoundAnywhereInTheHistory() {
        val days = (1..5).map { day(2026, 11, it) } + day(2026, 11, 20) + listOf(day(2026, 12, 11), day(2026, 12, 12))
        val p = progress(days.shuffled(java.util.Random(7)), day(2026, 12, 12))
        assertEquals(2, p.currentStreak)
        assertEquals(5, p.longestStreak)
        assertEquals(8, p.totalDays)
    }

    /** Two anchors on one day are still ONE logged day (an import can add a second anchor). */
    @Test
    fun duplicateAnchorsOnOneDay_countOnce() {
        val p = progress(listOf(day(2026, 12, 11), day(2026, 12, 11), day(2026, 12, 12), day(2026, 12, 12)), day(2026, 12, 12))
        assertEquals(2, p.totalDays)
        assertEquals(2, p.currentStreak)
    }

    /** A clock that was once set forward must not hand out a run. */
    @Test
    fun futureDates_areIgnored() {
        val p = progress(listOf(day(2026, 12, 12), day(2026, 12, 13), day(2026, 12, 14)), day(2026, 12, 12))
        assertEquals(1, p.totalDays)
        assertEquals(1, p.currentStreak)
        assertEquals(1, p.longestStreak)
        assertFalse(p.isLogged(day(2026, 12, 13)))
    }

    /** Europe/Berlin changes its clocks on 2026-10-25 and 2026-03-29. A run across either neither
     *  breaks nor doubles (calendar days carry no clock). */
    @Test
    fun runsSurviveDaylightSavingChanges() {
        assertEquals(5, progress((23..27).map { day(2026, 10, it) }, day(2026, 10, 27)).currentStreak)
        assertEquals(5, progress((27..31).map { day(2026, 3, it) }, day(2026, 3, 31)).longestStreak)
    }

    @Test
    fun runsCrossMonthAndYearBoundaries() {
        val p = progress(listOf(day(2026, 12, 30), day(2026, 12, 31), day(2027, 1, 1), day(2027, 1, 2)), day(2027, 1, 2))
        assertEquals(4, p.currentStreak)
    }

    @Test
    fun isLogged_isPerDay() {
        val p = progress(listOf(day(2026, 12, 10)), day(2026, 12, 12))
        assertTrue(p.isLogged(day(2026, 12, 10)))
        assertFalse(p.isLogged(day(2026, 12, 11)))
    }

    @Test
    fun longestIsNeverSmallerThanCurrent() {
        for (n in 0..40) {
            val today = day(2026, 6, 30)
            val p = progress((0 until n).map { today.minusDays(it.toLong()) }, today)
            assertEquals(n, p.currentStreak)
            assertEquals(n, p.longestStreak)
        }
    }

    // --- Month grid ---

    /** December 2026 starts on a Tuesday: Monday-first puts one empty cell before it, Sunday-first two. */
    @Test
    fun monthGrid_padsToTheFirstWeekday() {
        val cells = MonthGrid.cells(YearMonth.of(2026, 12), DayOfWeek.MONDAY)
        assertEquals(1 + 31, cells.size)
        assertNull(cells.first())
        assertEquals(day(2026, 12, 1), cells[1])
        assertEquals(day(2026, 12, 31), cells.last())
        assertEquals(2, MonthGrid.cells(YearMonth.of(2026, 12), DayOfWeek.SUNDAY).takeWhile { it == null }.size)
    }

    @Test
    fun monthGrid_februaryHas28or29Days() {
        assertEquals(28, MonthGrid.cells(YearMonth.of(2027, 2), DayOfWeek.MONDAY).filterNotNull().size)
        assertEquals(29, MonthGrid.cells(YearMonth.of(2028, 2), DayOfWeek.MONDAY).filterNotNull().size)
    }

    @Test
    fun everyDaySitsUnderItsWeekday() {
        for (first in listOf(DayOfWeek.MONDAY, DayOfWeek.SUNDAY, DayOfWeek.SATURDAY)) {
            val header = MonthGrid.weekdays(first)
            assertEquals(7, header.toSet().size)
            assertEquals(first, header.first())
            for (m in 1..12) {
                MonthGrid.cells(YearMonth.of(2027, m), first).forEachIndexed { index, cell ->
                    if (cell != null) assertEquals(header[index % 7], cell.dayOfWeek)
                }
            }
        }
    }

    @Test
    fun lastSevenDays_endAtToday_oldestFirst() {
        val week = MonthGrid.lastSevenDays(day(2027, 1, 2))
        assertEquals(7, week.size)
        assertEquals(day(2026, 12, 27), week.first())
        assertEquals(day(2027, 1, 2), week.last())
    }
}
