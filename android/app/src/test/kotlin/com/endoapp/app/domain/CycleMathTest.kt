package com.endoapp.app.domain

import com.endoapp.insights.SuppressionPeriod
import java.time.temporal.ChronoUnit
import com.endoapp.insights.InsightConfidence
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/**
 * Pure-JVM parity suite for [CycleMath.summarize] — the three honest cycle states (mirrors the iOS
 * `CycleMathTests` / `CycleSummaryTests`), pinning T-24-05 (no phantom cycle):
 *   • suppressed  → the off-state.
 *   • < 2 cycles  → not-enough-data (no fabricated cycleDay).
 *   • regular     → a derived cycleDay + a next-period RANGE + confidence CAPPED at MEDIUM.
 * No Room, no clock: `today` is injected, all date math is `LocalDate`.
 */
class CycleMathTest {

    private val base: LocalDate = LocalDate.of(2025, 1, 1)

    @Test
    fun suppressed_returnsOffState() {
        val s = CycleMath.summarize(
            bleedingDays = listOf(base, base.plusDays(28)),
            isSuppressed = true,
            today = base.plusDays(30),
        )
        assertEquals(CycleSummary.suppressed, s)
        assertTrue(s.isSuppressed)
        assertNull(s.cycleDay)
        assertNull(s.nextPeriod)
        assertFalse(s.hasEnoughData)
        assertEquals(InsightConfidence.NONE, s.confidence)
    }

    @Test
    fun singleRun_returnsNotEnoughData() {
        // One period (two consecutive bleed days = one run) → 0 start-to-start gaps → not meaningful.
        val s = CycleMath.summarize(
            bleedingDays = listOf(base, base.plusDays(1)),
            isSuppressed = false,
            today = base.plusDays(5),
        )
        assertEquals(CycleSummary.notEnoughData, s)
        assertFalse(s.hasEnoughData)
        assertNull(s.cycleDay)
        assertNull(s.nextPeriod)
    }

    @Test
    fun regularHistory_derivesCycleDayAndRange_confidenceNeverHigh() {
        // Runs at 0, 28, 56, 84 (each a 2-day period) → gaps [28,28,28], median 28, spread 0, 3 cycles.
        val bleedingDays = listOf(0L, 28L, 56L, 84L).flatMap { start ->
            listOf(base.plusDays(start), base.plusDays(start + 1))
        }
        val lastStart = base.plusDays(84)
        val today = lastStart.plusDays(5)

        val s = CycleMath.summarize(bleedingDays = bleedingDays, isSuppressed = false, today = today)

        assertTrue(s.hasEnoughData)
        assertFalse(s.isSuppressed)
        assertEquals(6, s.cycleDay) // 5 days since last start, +1
        val range = s.nextPeriod
        assertNotNull(range)
        // A next-period date RANGE (never a single date): start strictly before end.
        assertTrue("range must be non-degenerate", range!!.start < range.endInclusive)
        // Centered on lastStart + median (28); MEDIUM pad = 3, spread 0 → ±3.
        assertEquals(lastStart.plusDays(28 - 3), range.start)
        assertEquals(lastStart.plusDays(28 + 3), range.endInclusive)
        // A cycle estimate is NEVER HIGH (D-02).
        assertTrue("confidence must never be HIGH", s.confidence <= InsightConfidence.MEDIUM)
        assertEquals(InsightConfidence.MEDIUM, s.confidence)
    }

    @Test
    fun exactlyTwoCycles_isEnoughData() {
        // Boundary: starts at 0, 28, 56 → gaps [28,28] (exactly 2) → derived, MEDIUM (tight).
        val bleedingDays = listOf(base, base.plusDays(28), base.plusDays(56))
        val s = CycleMath.summarize(
            bleedingDays = bleedingDays,
            isSuppressed = false,
            today = base.plusDays(60),
        )
        assertTrue(s.hasEnoughData)
        assertNotNull(s.cycleDay)
        assertEquals(InsightConfidence.MEDIUM, s.confidence)
    }

    @Test
    fun irregularHistory_derivesWithLowConfidence() {
        // Single-day runs at 0, 21, 49, 90 → gaps [21,28,41], spread 41-21 = 20 (> 9) → LOW, per iOS
        // CycleMath (which derives even for wide spread, capped low — never a phantom, just uncertain).
        val bleedingDays = listOf(base, base.plusDays(21), base.plusDays(49), base.plusDays(90))
        val s = CycleMath.summarize(
            bleedingDays = bleedingDays,
            isSuppressed = false,
            today = base.plusDays(100),
        )
        assertTrue(s.hasEnoughData)
        assertEquals(InsightConfidence.LOW, s.confidence)
        assertTrue(s.confidence <= InsightConfidence.MEDIUM)
    }

    @Test
    fun emptyHistory_returnsNotEnoughData() {
        val s = CycleMath.summarize(bleedingDays = emptyList(), isSuppressed = false, today = base)
        assertEquals(CycleSummary.notEnoughData, s)
    }

    // Mirrors the iOS `forgottenDayInsideAPeriod_doesNotStartANewCycle`.
    @Test
    fun forgottenDayInsideAPeriod_doesNotStartANewCycle() {
        val complete = listOf(0, 28, 56, 84).flatMap { start -> (0L..4L).map { base.plusDays(start + it) } }
        fun summary(days: List<LocalDate>) = CycleMath.summarize(days, isSuppressed = false, today = base.plusDays(90))
        val expected = summary(complete)
        assertEquals(7, expected.cycleDay)
        for (missing in listOf(listOf(57L), listOf(57L, 58L), listOf(1L, 30L, 86L))) {
            assertEquals(expected, summary(complete - missing.map { base.plusDays(it) }.toSet()))
        }
        // Bleeding ten days into a cycle is not a new cycle either.
        assertEquals(expected, summary(complete + base.plusDays(66) + base.plusDays(67)))
    }

    // Mirrors the iOS `periodsAtTheTwoLimits`.
    @Test
    fun periodsAtTheTwoLimits() {
        fun starts(vararg offsets: Long) = CycleMath.periodRuns(offsets.map { base.plusDays(it) }).map { it.first() }
        assertEquals(listOf(base), starts(0, 3)) // two unlogged days: still one period
        assertEquals(listOf(base), starts(0, 14)) // too soon for a new cycle
        assertEquals(listOf(base, base.plusDays(15)), starts(0, 15))
    }

    /** Three-day periods starting on these day offsets (the iOS test helper `bleedingDays(starts:)`). */
    private fun periods(starts: List<Int>): List<LocalDate> =
        starts.flatMap { start -> (0L..2L).map { base.plusDays(start + it) } }

    // Mirrors the iOS `veryIrregularCycler_windowWithheld_cycleDayKept`.
    @Test
    fun veryIrregularCycles_windowWithheld_cycleDayKept() {
        // Gaps of 24, 35, 27, 40 days → spread 16: the window would span 26 days.
        val s = CycleMath.summarize(periods(listOf(0, 24, 59, 86, 126)), isSuppressed = false, today = base.plusDays(130))
        assertTrue(s.hasEnoughData)
        assertTrue(s.estimateWithheld)
        assertNull(s.nextPeriod)
        assertEquals(5, s.cycleDay)
        assertEquals(InsightConfidence.LOW, s.confidence)
    }

    // Mirrors the iOS `shownWindow_neverWiderThanTheLimit`.
    @Test
    fun shownWindow_isNeverWiderThanTheLimit() {
        fun summary(starts: List<Int>, today: Long) = CycleMath.summarize(periods(starts), isSuppressed = false, today = base.plusDays(today))
        for (spread in 0..30) {
            for (starts in listOf(listOf(0, 28, 56 + spread), listOf(0, 28, 56, 84, 112 + spread))) {
                val s = summary(starts, today = 150)
                val window = s.nextPeriod
                assertEquals("exactly one of the two: a window or the note", window == null, s.estimateWithheld)
                if (window != null) {
                    assertTrue(ChronoUnit.DAYS.between(window.start, window.endInclusive) <= CycleMath.MAX_USEFUL_WINDOW_DAYS)
                }
            }
        }
        // The boundary: three cycle lengths 9 days apart are shown, 10 days apart are not.
        assertNotNull(summary(listOf(0, 28, 56, 93), today = 100).nextPeriod)
        assertNull(summary(listOf(0, 28, 56, 94), today = 100).nextPeriod)
    }

    // Mirrors the iOS `cycleEstimatesStartOverAfterAFinishedPeriod`.
    @Test
    fun estimateStartsOverAfterAFinishedNoCyclePeriod() {
        val days = listOf("2026-01-05", "2026-03-01", "2026-04-30", "2026-05-20", "2026-06-18").map(LocalDate::parse)
        val ended = SuppressionPeriod(LocalDate.parse("2026-02-10"), LocalDate.parse("2026-04-30"))
        assertEquals(days.takeLast(2), CycleMath.daysForCycleEstimate(days, listOf(ended)))
        // No finished period: every day counts (an open one is handled by the "off" state itself).
        assertEquals(days, CycleMath.daysForCycleEstimate(days, listOf(ended.copy(end = null))))
        assertEquals(days, CycleMath.daysForCycleEstimate(days, emptyList()))
    }
}
