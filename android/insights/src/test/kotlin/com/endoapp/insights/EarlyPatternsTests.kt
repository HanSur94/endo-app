// GitHub issue #25 — mirror of the Swift `EarlyPatternsTests`: the descriptive overview cards, and a
// simulation of how often an early pattern appears by chance and how much sooner a real one shows.
package com.endoapp.insights

import com.endoapp.insights.l10n.PolicyLanguage
import com.endoapp.insights.l10n.forLanguage
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Assertions.fail
import org.junit.jupiter.api.Test
import java.time.DayOfWeek

class EarlyPatternsTests {

    private val today = Fixtures.day(0)

    private fun pain(offset: Int, severity: Int): DaySnapshot =
        Fixtures.snapshot(offset = offset, symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, severity)))

    private fun early(snapshots: List<DaySnapshot>): List<Insight> = EarlyPatternsEngine.insights(from = snapshots, asOf = today)

    // MARK: Usual level

    @Test
    fun baseline_namesTheMiddleAndTheSpread_fromSevenReadings() {
        val snapshots = listOf(8, 2, 5, 3, 6, 3, 4).mapIndexed { index, value -> pain(-index, value) }
        val card = early(snapshots).first { it.signalKey == "symptom.pelvicPain.baseline" }
        assertEquals("Pelvic pain: your usual severity is around 4", card.headline)
        assertEquals("Across 7 logged days, half of your readings were between 3 and 5; the lowest was 2 and the highest 8.", card.detail)
        assertEquals(7, card.sampleSize)
        assertEquals(InsightKind.TREND, card.kind)
        assertEquals(TrendWindow.ALL_TIME, card.window)
        assertTrue(early(snapshots.take(6)).isEmpty(), "Six readings are too few to call anything usual.")
    }

    @Test
    fun baseline_isWrittenForTheTwoMostLoggedSymptomsOnly() {
        val snapshots = (0 until 10).map { offset ->
            Fixtures.snapshot(
                offset = -offset,
                symptoms = listOf(
                    SymptomPoint(SymptomType.PELVIC_PAIN, 5), SymptomPoint(SymptomType.FATIGUE, 4),
                    SymptomPoint(SymptomType.HEADACHE, if (offset < 8) 3 else null),
                ),
            )
        }
        val keys = early(snapshots).map { it.signalKey }.filter { it.endsWith(".baseline") }
        assertEquals(listOf("symptom.fatigue.baseline", "symptom.pelvicPain.baseline"), keys)
    }

    // MARK: Weekdays

    @Test
    fun weekday_namesHighestAndLowest_whenTheyDifferByAPoint() {
        // Fixtures.day(0) is Wednesday 1 January 2025. Three weeks, daily.
        val snapshots = (0 until 21).map { back ->
            val severity = when (Fixtures.day(-back).dayOfWeek) {
                DayOfWeek.TUESDAY -> 7
                DayOfWeek.SATURDAY -> 2
                else -> 4
            }
            pain(-back, severity)
        }
        val card = early(snapshots).first { it.signalKey == "symptom.pelvicPain.weekday" }
        assertEquals("Pelvic pain: highest on Tuesdays, lowest on Saturdays so far", card.headline)
        assertTrue(card.detail.startsWith("Average severity was 7.0 across 3 Tuesdays and 2.0 across 3 Saturdays."))
        assertEquals(InsightConfidence.LOW, card.confidence)
    }

    @Test
    fun weekday_saysNothing_onFlatData_orBeforeTwoWeeks() {
        assertFalse(early((0 until 28).map { pain(-it, 4) }).any { it.signalKey.endsWith(".weekday") })
        assertFalse(early((0 until 13).map { pain(-it, if (it % 7 == 0) 9 else 2) }).any { it.signalKey.endsWith(".weekday") })
    }

    // MARK: What changed

    @Test
    fun changes_compareTheLastWeek_whenThereIsNoMonthBefore() {
        val card = early((0 until 14).map { pain(-it, if (it < 7) 6 else 3) }).first { it.signalKey == InsightSignal.changes }
        assertEquals(TrendWindow.LAST7, card.window)
        assertEquals("What changed in the last 7 days", card.headline)
        assertEquals("Pelvic pain severity averaged 6.0, up from 3.0.", card.detail)
    }

    @Test
    fun changes_compareTheLastThirtyDays_onceThereAreSixty() {
        val snapshots = (0 until 60).map { back ->
            Fixtures.snapshot(
                offset = -back,
                symptoms = listOf(
                    SymptomPoint(SymptomType.PELVIC_PAIN, if (back < 30) 3 else 6),
                    SymptomPoint(SymptomType.FATIGUE, 5),
                ),
            )
        }
        val card = early(snapshots).first { it.signalKey == InsightSignal.changes }
        assertEquals(TrendWindow.LAST30, card.window)
        assertEquals(
            "Pelvic pain severity averaged 3.0, down from 6.0. The other severities you logged in both periods stayed about the same.",
            card.detail,
        )
    }

    @Test
    fun changes_sayWhenNothingMoved_andStaySilentWithoutAPeriodBefore() {
        val steady = early((0 until 14).map { pain(-it, 4) }).first { it.signalKey == InsightSignal.changes }
        assertEquals("The last 7 days looked much like the 7 days before", steady.headline)
        assertFalse(early((0 until 8).map { pain(-it, 4) }).any { it.signalKey == InsightSignal.changes })
    }

    // MARK: Copy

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

    /** A logger with several factors and symptoms; `effect` points are added to pelvic pain on caffeine days. */
    private fun simulated(days: Int, effect: Double, seed: ULong): List<DaySnapshot> {
        val rng = Generator(seed)
        fun severity(level: Double, sd: Double): Int = Math.round(level + sd * rng.normal()).toInt().coerceIn(0, 10)
        return (0 until days).map { index ->
            val caffeine = rng.unit() < 0.5
            val food = mutableListOf<FoodTag>()
            if (caffeine) food.add(FoodTag.CAFFEINE)
            if (rng.unit() < 0.4) food.add(FoodTag.DAIRY)
            if (rng.unit() < 0.2) food.add(FoodTag.ALCOHOL)
            if (rng.unit() < 0.3) food.add(FoodTag.HIGH_SUGAR)
            val symptoms = mutableListOf(
                SymptomPoint(SymptomType.PELVIC_PAIN, severity(4 + (if (caffeine) effect else 0.0), 1.5)),
                SymptomPoint(SymptomType.FATIGUE, severity(4.0, 2.0)),
            )
            if (rng.unit() < 0.4) symptoms.add(SymptomPoint(SymptomType.HEADACHE, severity(4.0, 1.5)))
            val activity = if (rng.unit() < 0.4) ActivityType.WALKING else null
            val sleep = if (rng.unit() < 0.3) SleepQuality.POOR else SleepQuality.GOOD
            val stress = (rng.unit() * 11).toInt()
            val mood = 1 + (rng.unit() * 5).toInt()
            Fixtures.snapshot(
                offset = index - days + 1, symptoms = symptoms, foodTags = food,
                activityType = activity, sleepQuality = sleep, stress = stress, mood = mood,
            )
        }
    }

    @Test
    fun everySentence_passesTheGate_inEnglishAndGerman() {
        var seen = 0
        val germanPolicy = ForbiddenTerms.forLanguage(PolicyLanguage.DE)
        for (language in InsightLanguage.entries) {
            InsightLanguage.withLanguage(language) {
                for (seed in 1..40) {
                    val snapshots = simulated(days = 12 + seed, effect = if (seed % 2 == 0) 3.0 else -3.0, seed = seed.toULong() * 31uL)
                    val cards = EarlyPatternsEngine.insights(from = snapshots, asOf = today) +
                        CorrelationEngine.insights(from = snapshots, asOf = today).filter { it.signalKey.startsWith("emerging.") }
                    for (card in cards) {
                        assertNull(ForbiddenTerms.violation(card.headline), "$language: ${card.headline}")
                        assertNull(ForbiddenTerms.violation(card.detail), "$language: ${card.detail}")
                        if (language == InsightLanguage.DE) {
                            assertNull(germanPolicy.violation(card.headline), card.headline)
                            assertNull(germanPolicy.violation(card.detail), card.detail)
                        }
                        seen += 1
                    }
                }
            }
        }
        assertTrue(seen > 100)
    }

    @Test
    fun anEarlyPattern_isWordedAsEarly_atTheLowestConfidence_andIsNoRecommendation() {
        for (seed in 1..200) {
            val snapshots = simulated(days = 16, effect = 3.0, seed = seed.toULong() * 7919uL)
            val all = InsightsEngine.insights(from = snapshots, asOf = today)
            val card = all.firstOrNull { it.signalKey.startsWith("emerging.") } ?: continue
            assertEquals(InsightKind.CORRELATION, card.kind)
            assertEquals(InsightConfidence.LOW, card.confidence)
            assertTrue(card.headline.startsWith("Early pattern: "))
            assertTrue(card.detail.contains("observed days so far") && card.detail.contains("more observed days give a firmer picture"))
            val firmKey = card.signalKey.removePrefix("emerging.")
            assertFalse(all.any { it.signalKey == firmKey }, "The same pair is not shown as early AND as a finding.")
            assertFalse(all.any { it.kind == InsightKind.RECOMMENDATION && it.signalKey.contains(firmKey) })
            return
        }
        fail<Unit>("No simulated logger produced an early pattern.")
    }

    // MARK: Simulation — chance and real effects

    private class Shares(val early: Double, val firm: Double, val pairShown: Double, val pairFirm: Double)

    private fun shares(days: Int, effect: Double, loggers: Int = 200): Shares {
        var early = 0
        var firm = 0
        var pairShown = 0
        var pairFirm = 0
        fun isPair(card: Insight) = card.signalKey.contains("food.caffeine") && card.signalKey.contains("pelvicPain")
        for (logger in 1..loggers) {
            val snapshots = simulated(days = days, effect = effect, seed = logger.toULong() * 104_729uL + days.toULong())
            val cards = CorrelationEngine.insights(from = snapshots, asOf = today)
            val earlyCards = cards.filter { it.signalKey.startsWith("emerging.") }
            val firmCards = cards.filter { !it.signalKey.startsWith("emerging.") }
            if (earlyCards.isNotEmpty()) early += 1
            if (firmCards.isNotEmpty()) firm += 1
            if (cards.any(::isPair)) pairShown += 1
            if (firmCards.any(::isPair)) pairFirm += 1
        }
        val n = loggers.toDouble()
        return Shares(early / n, firm / n, pairShown / n, pairFirm / n)
    }

    @Test
    fun whenNothingGoesWithAnything_anEarlyPatternIsRare() {
        for (days in listOf(14, 21, 30, 45)) {
            val result = shares(days = days, effect = 0.0)
            println("EARLY-NULL days=$days early=${result.early} firm=${result.firm}")
            assertTrue(result.early <= 0.10, "A chance early pattern should reach one logger in ten at most; got ${result.early}.")
        }
    }

    @Test
    fun aRealDifference_showsSoonerAsAnEarlyPattern() {
        // The bars were 0.10 / 0.50 / 0.85 before December 2026. Since then every factor is also tested
        // the day before and two days before, in the SAME false-discovery family (issue #26), a day without
        // any food tag no longer counts as "no caffeine" (issue #27), and small samples get the exact
        // test. Fewer chance findings, at the price of a later first sighting: 0.02 / 0.285 / 0.645.
        // With the corrections for day-to-day dependence and for the weekday (issue #27, see
        // `DependenceAndWeekdayTests`) measured 0.02 / 0.25 / 0.565.
        for ((days, atLeast) in listOf(14 to 0.01, 21 to 0.20, 30 to 0.55)) {
            val result = shares(days = days, effect = 3.0)
            println("EARLY-REAL days=$days pairShown=${result.pairShown} pairFirm=${result.pairFirm}")
            assertTrue(result.pairShown >= atLeast)
            assertTrue(result.pairShown >= result.pairFirm)
        }
    }
}
