// GitHub issue #23 — mirror of the Swift `FlareTrackRecordTests`: the early-warning card says what a
// harder stretch is (in the user's own numbers) and how often the same pattern was followed by one in
// their past year. A pattern that mostly was NOT followed by one is withheld.
package com.endoapp.insights

import com.endoapp.insights.l10n.PolicyLanguage
import com.endoapp.insights.l10n.forLanguage
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.time.LocalDate

class FlareTrackRecordTests {

    private val anchor: LocalDate = LocalDate.of(2025, 1, 1)

    /** Deterministic generator (SplitMix64), the same sequence as the Swift test. */
    private class Generator(var state: ULong) {
        fun next(): ULong {
            state += 0x9E3779B97F4A7C15uL
            var z = state
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            return z xor (z shr 31)
        }
        fun unit(): Double = (next() shr 11).toDouble() / (1L shl 53).toDouble()
        fun normal(): Double { var sum = 0.0; repeat(12) { sum += unit() }; return sum - 6 }
    }

    private fun day(offset: Int): LocalDate = anchor.plusDays(offset.toLong())

    private fun snap(offset: Int, severity: Int): DaySnapshot = DaySnapshot.of(
        day = day(offset),
        symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, severity)),
    )

    /** Swift's `.rounded()` (half away from zero), so both platforms simulate the same readings. */
    private fun severity(level: Double, sd: Double, rng: Generator): Int =
        Math.round(level + sd * rng.normal()).toInt().coerceIn(0, 10)

    /** 400 days of pelvic pain around [base]. Every [period] days the level is [lift] higher for [length]
     *  days; the most recent such stretch began [lastStart] days before today. */
    private fun history(base: Double, lift: Double, length: Int, period: Int, lastStart: Int, sd: Double, seed: ULong = 42uL): List<DaySnapshot> {
        val rng = Generator(seed)
        return (0 until 400).map { index ->
            val age = 399 - index
            var inStretch = false
            var start = lastStart
            while (start - length < 400) {
                if (age <= start && age > start - length) inStretch = true
                start += period
            }
            snap(-age, severity(if (inStretch) base + lift else base, sd, rng))
        }
    }

    private fun visible(snapshots: List<DaySnapshot>, offset: Int) = snapshots.filter { !it.day.isAfter(day(offset)) }

    private fun warning(snapshots: List<DaySnapshot>, offset: Int = 0): Insight? =
        FlareEngine.flareWarning(from = visible(snapshots, offset), asOf = day(offset))
            .firstOrNull { it.kind == InsightKind.FLARE && !it.isInsufficiencyNotice }

    private fun firstWarningOffset(snapshots: List<DaySnapshot>, lastDays: Int): Int? =
        ((-lastDays + 1)..0).firstOrNull { warning(snapshots, it) != null }

    @Test
    fun hardDayThreshold_isTheLevelFourOfFiveReadingsStayAtOrBelow() {
        val snaps = (0 until 20).map { snap(-it, if (it < 4) 7 else 3) }
        assertEquals(3, FlareEngine.hardDayThreshold(SymptomType.PELVIC_PAIN, snaps, upTo = day(0)))
    }

    @Test
    fun hardDayThreshold_needsEnoughReadings_andReadsNothingAfterTheDay() {
        val few = (0 until 13).map { snap(-it, 4) }
        assertNull(FlareEngine.hardDayThreshold(SymptomType.PELVIC_PAIN, few, upTo = day(0)))
        val past = (10 until 30).map { snap(-it, 2) }
        val later = (0 until 10).map { snap(-it, 9) }
        assertEquals(2, FlareEngine.hardDayThreshold(SymptomType.PELVIC_PAIN, past + later, upTo = day(-10)))
    }

    @Test
    fun recurringLongStretches_showTheCardWithItsRecord() {
        val snaps = history(base = 3.0, lift = 4.0, length = 10, period = 60, lastStart = 6, sd = 0.8)
        val offset = firstWarningOffset(snaps, lastDays = 7)
        assertNotNull(offset, "A 4-point rise that began 6 days ago should show the card.")
        val insight = warning(snaps, offset!!)!!
        val record = FlareEngine.trackRecord(visible(snaps, offset), today0 = day(offset))
        println("TRACK long stretches: day $offset record $record")
        assertTrue(record.signals >= 3)
        assertTrue(record.held.toDouble() / record.signals >= 0.5)
        assertTrue(insight.detail.contains("${record.held} of the ${record.signals} earlier occasions"))
        assertTrue(insight.detail.contains("a harder stretch here means two or more days within a week above"))
    }

    @Test
    fun recurringShortBursts_thatDoNotContinue_areWithheld() {
        val snaps = history(base = 3.0, lift = 5.0, length = 5, period = 60, lastStart = 6, sd = 0.5)
        var patternDays = 0
        for (offset in -6..0) {
            val seen = visible(snaps, offset)
            FlareEngine.risingSeveritySignal(seen, today0 = day(offset)) ?: continue
            patternDays += 1
            val record = FlareEngine.trackRecord(seen, today0 = day(offset))
            println("TRACK short bursts: day $offset record $record")
            assertTrue(record.signals >= FlareEngine.minScoredSignals)
            assertTrue(record.held.toDouble() / record.signals < FlareEngine.minHeldShare)
            assertNull(warning(snaps, offset), "A pattern that was mostly not followed by a harder stretch must be withheld.")
        }
        assertTrue(patternDays > 0, "The rising pattern itself should show on at least one of the last 7 days.")
    }

    @Test
    fun firstOccurrence_isShown_andSaysThereIsNoRecordYet() {
        val rng = Generator(7uL)
        val snaps = (0 until 400).map { index ->
            val age = 399 - index
            snap(-age, severity(if (age <= 6) 7.0 else 3.0, 0.3, rng))
        }
        val offset = firstWarningOffset(snaps, lastDays = 7)
        assertNotNull(offset)
        assertEquals(FlareEngine.TrackRecord(0, 0), FlareEngine.trackRecord(visible(snaps, offset!!), today0 = day(offset)))
        assertTrue(warning(snaps, offset)!!.detail.contains("no record yet"))
    }

    @Test
    fun oneStretch_isOneOccurrence_andNeedsAFullWeekAfterIt() {
        val snaps = history(base = 3.0, lift = 4.0, length = 10, period = 60, lastStart = 6, sd = 0.3)
        assertEquals(FlareEngine.TrackRecord(6, 6), FlareEngine.trackRecord(snaps, today0 = day(0)))
    }

    @Test
    fun aRealRiseAfterASteadyYear_isStillMostlyShown() {
        val seeds = (1..20).map { (it * 104_729).toULong() }
        var shown = 0
        var withheldByRecord = 0
        for (seed in seeds) {
            val rng = Generator(seed)
            val snaps = (0 until 400).map { index ->
                val age = 399 - index
                snap(-age, severity(if (age < 10) 7.0 else 4.0, 1.5, rng))
            }
            if (firstWarningOffset(snaps, lastDays = 10) != null) {
                shown += 1
            } else if (FlareEngine.trackRecord(snaps, today0 = day(0)).signals >= FlareEngine.minScoredSignals) {
                withheldByRecord += 1
            }
        }
        println("TRACK real rise after a steady year: shown $shown of ${seeds.size}, withheld by record $withheldByRecord")
        assertTrue(shown.toDouble() / seeds.size >= 0.8)
    }

    /** Small rises that were not followed by a harder stretch (five days at +3 every 60 days), then a far
     *  larger sustained rise. The small ones must not swallow the large one — and a further small one stays
     *  withheld. */
    @Test
    fun aRiseLargerThanEveryEarlierMiss_isShownDespiteAPoorRecord() {
        fun snaps(finalLift: Double, finalLength: Int): List<DaySnapshot> {
            val rng = Generator(42uL)
            return (0 until 400).map { index ->
                val age = 399 - index
                var level = 3.0
                var start = 45
                while (start - 5 < 400) {
                    if (age <= start && age > start - 5) level = 6.0
                    start += 60
                }
                if (age < finalLength) level = 3.0 + finalLift
                snap(-age, severity(level, 0.5, rng))
            }
        }
        val large = snaps(finalLift = 6.0, finalLength = 7)
        val record = FlareEngine.trackRecord(large, today0 = day(0))
        assertTrue(record.signals >= FlareEngine.minScoredSignals)
        assertTrue(record.held.toDouble() / record.signals < FlareEngine.minHeldShare, "The record is poor: $record")
        val largestMiss = record.largestMissedRise!!
        val rising = FlareEngine.risingSeveritySignal(large, today0 = day(0))!!
        println("TRACK larger-than-misses: record ${record.held}/${record.signals}, largest miss $largestMiss, now ${rising.rise}")
        assertTrue(rising.rise > largestMiss + TrendsEngine.directionBand)

        val insight = warning(large)
        assertNotNull(insight, "A rise far above every earlier miss is shown.")
        assertTrue(insight!!.detail.contains(FlareCopyText.largerThanMisses))
        assertTrue(insight.detail.contains(FlareCopyText.trackRecord(record.signals, record.held)), "The poor record is still stated.")

        val small = snaps(finalLift = 3.0, finalLength = 5)
        assertTrue((-6..0).all { warning(small, it) == null }, "A rise no larger than the earlier misses stays withheld.")
    }

    /** Once per language, as the Swift case (parameterised over `InsightLanguage.en` and `.de`). In German the
     *  sentences are checked against the German policy itself, not only through `ForbiddenTerms`. */
    @Test
    fun copy_passesTheClaimsPolicy() {
        for (language in InsightLanguage.entries) {
            InsightLanguage.withLanguage(language) {
                val sentences = listOf(FlareCopyText.definition(TrendsEngine.displayName(SymptomType.PELVIC_PAIN), 6)) +
                    listOf(0 to 0, 1 to 1, 1 to 0, 5 to 3).map { FlareCopyText.trackRecord(it.first, it.second) } +
                    listOf(FlareCopyText.largerThanMisses)
                assertEquals(6, sentences.toSet().size, "$language: six different sentences")
                for (sentence in sentences) {
                    val violation =
                        if (language == InsightLanguage.DE) ForbiddenTerms.forLanguage(PolicyLanguage.DE).violation(sentence)?.term
                        else ForbiddenTerms.violation(sentence)
                    assertNull(violation, "$language: '$violation' in: $sentence")
                    assertNull(ForbiddenTerms.violation(sentence), "$language (the gate's own call): in: $sentence")
                }
            }
        }
        val english = FlareCopyText.largerThanMisses
        val german = InsightLanguage.withLanguage(InsightLanguage.DE) { FlareCopyText.largerThanMisses }
        assertTrue(english != german, "The German run must really be German.")
    }
}
