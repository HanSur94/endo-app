// GitHub issue #27 — mirror of the Swift `DependenceAndWeekdayTests`: the dependence estimate on small
// examples with a known answer, and a simulation of loggers whose days resemble the day before, or whose
// weekends differ, while nothing goes with anything. Same sequences and same bars as in Swift.
package com.endoapp.insights

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.time.DayOfWeek
import kotlin.math.sqrt

class DependenceAndWeekdayTests {

    // MARK: The dependence estimate

    private fun days(present: List<Boolean>, values: List<Double>, step: Int = 1): List<CorrelationStats.PairedDay> =
        present.indices.map { CorrelationStats.PairedDay(0, 0, (it * step).toLong(), present[it], values[it]) }

    private fun levels(present: List<Boolean>): List<Double> = present.map { if (it) 7.0 else 2.0 }

    @Test
    fun alternatingDays_areTreatedAsIndependent() {
        val present = (0 until 40).map { it % 2 == 0 }
        assertEquals(1.0, CorrelationStats.varianceInflation(days(present, levels(present)), 1))
    }

    @Test
    fun oneChangeInTheMiddle_countsAsStrongDependence() {
        // Twenty days with, then twenty without: r = (40/39)·(37/40) = 37/39 for both series.
        val present = (0 until 40).map { it < 20 }
        val r = 37.0 / 39.0
        assertEquals((1 + r * r) / (1 - r * r), CorrelationStats.varianceInflation(days(present, levels(present)), 1), 1e-9)
    }

    @Test
    fun slowStretchesUnderDailyNoise_countMoreThanTheirNeighboursShow() {
        // Stretches of 15 days for both series, with single days out of line. The neighbouring days
        // alone would give 1.12.
        val runs = (0 until 120).map { (it / 15) % 2 == 0 }
        val present = runs.indices.map { runs[it] != (it % 5 == 3) }
        val values = runs.indices.map { (if (runs[it]) 6.0 else 3.0) + (if (it % 7 == 1) 2.0 else 0.0) }
        assertEquals(1.852291415, CorrelationStats.varianceInflation(days(present, values), 1), 1e-6)
    }

    @Test
    fun thePhaseFactor_isNotPersistentJustBecausePhasesLastSeveralDays() {
        // Four phases of seven days with levels of their own and nothing else: one stratum, four levels.
        val list = (0 until 84).map { i ->
            CorrelationStats.PairedDay(0, (i / 7) % 4, i.toLong(), (i / 7) % 4 == 0, ((i / 7) % 4) * 2.0 + (i % 2).toDouble())
        }
        assertEquals(1.0, CorrelationStats.varianceInflation(list, 4))
    }

    @Test
    fun onlyOnePersistentSeries_changesNothing_andGapsAreNotNeighbours() {
        val runs = (0 until 40).map { it < 20 }
        val alternating = (0 until 40).map { if (it % 2 == 0) 5.0 else 3.0 }
        assertEquals(1.0, CorrelationStats.varianceInflation(days(runs, alternating), 1))
        // Logged every second day only: no neighbouring days, nothing to estimate.
        assertEquals(1.0, CorrelationStats.varianceInflation(days(runs, levels(runs), step = 2), 1))
    }

    @Test
    fun aLevelThatFollowsTheStratum_isNotPersistence() {
        // Two strata, one after the other, with different levels; inside each the days alternate.
        val list = (0 until 40).map { i ->
            CorrelationStats.PairedDay(i / 20, i / 20, i.toLong(), i % 2 == 0, (if (i < 20) 1.0 else 8.0) + (i % 2).toDouble())
        }
        assertEquals(1.0, CorrelationStats.varianceInflation(list, 2))
    }

    @Test
    fun dependentRankP_isTheRankP_withoutInflation_andGrowsWithIt() {
        val stratum = CorrelationStats.RankStratum((0 until 20).map { (4 + it % 4).toDouble() }, (0 until 20).map { (2 + it % 4).toDouble() })
        val ranks = CorrelationStats.stratifiedRanks(listOf(stratum))!!
        val plain = CorrelationStats.dependentRankP(ranks, 1.0)
        assertEquals(CorrelationStats.mannWhitneyP(stratum.present, stratum.absent), plain)
        assertTrue(CorrelationStats.dependentRankP(ranks, 2.0) > plain)
        assertTrue(CorrelationStats.dependentRankP(ranks, 10.0) > CorrelationStats.dependentRankP(ranks, 2.0))
    }

    @Test
    fun aFactorStretchFollowedByAStretchWithout_isNoFinding() {
        fun cards(offset: (Int) -> Int): List<Insight> = CorrelationEngine.insights(
            (0 until 40).map { i ->
                Fixtures.snapshot(
                    offset = offset(i), symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i < 20) 7 else 2)),
                    foodTags = listOf(if (i < 20) FoodTag.DAIRY else FoodTag.CAFFEINE),
                )
            },
            Fixtures.day(0),
        )
        assertTrue(cards { -it }.isEmpty())
        assertTrue(cards { Fixtures.inTurns(it) }.any { it.signalKey == "correlation.food.dairy.symptom.pelvicPain" })
    }

    // MARK: Simulation

    /** SplitMix64, the same sequence as the Swift test. */
    private class Generator(var state: ULong) {
        fun unit(): Double {
            state += 0x9E3779B97F4A7C15uL
            var z = state
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            z = z xor (z shr 31)
            return (z shr 11).toDouble() / (1L shl 53).toDouble()
        }
        fun normal(): Double { var sum = 0.0; repeat(12) { sum += unit() }; return sum - 6 }
    }

    /** A logger with eight factors and three symptoms. [rho]: every factor is the same as the day before with
     *  this probability, and the noise of every symptom has this day-to-day correlation. [followsWeek]:
     *  caffeine and alcohol are logged more on weekends and pelvic pain is 3 points higher then, whatever was
     *  logged. [effect] points are added to pelvic pain on caffeine days. */
    private fun simulated(count: Int, rho: Double, followsWeek: Boolean, effect: Double, seed: ULong): List<DaySnapshot> {
        val rng = Generator(seed)
        fun severity(level: Double, sd: Double, noise: Double): Int = Math.round(level + sd * noise).toInt().coerceIn(0, 10)
        val before = BooleanArray(8)
        val noiseBefore = DoubleArray(3)
        return (0 until count).map { index ->
            fun logged(factor: Int, share: Double): Boolean {
                val draw = rng.unit()
                val keep = rng.unit()
                if (index == 0 || keep >= rho) before[factor] = draw < share
                return before[factor]
            }
            fun noise(symptom: Int): Double {
                val fresh = rng.normal()
                noiseBefore[symptom] = if (index == 0) fresh else rho * noiseBefore[symptom] + sqrt(1 - rho * rho) * fresh
                return noiseBefore[symptom]
            }
            val offset = index - count + 1
            val weekday = Fixtures.day(offset).dayOfWeek
            val weekend = followsWeek && (weekday == DayOfWeek.SATURDAY || weekday == DayOfWeek.SUNDAY)
            val caffeine = logged(0, if (followsWeek) (if (weekend) 0.85 else 0.35) else 0.5)
            val food = mutableListOf<FoodTag>()
            if (caffeine) food.add(FoodTag.CAFFEINE)
            if (logged(1, 0.4)) food.add(FoodTag.DAIRY)
            if (logged(2, if (followsWeek) (if (weekend) 0.7 else 0.1) else 0.2)) food.add(FoodTag.ALCOHOL)
            if (logged(3, 0.3)) food.add(FoodTag.HIGH_SUGAR)
            val symptoms = mutableListOf(
                SymptomPoint(
                    SymptomType.PELVIC_PAIN,
                    severity(4 + (if (caffeine) effect else 0.0) + (if (weekend) 3.0 else 0.0), 1.5, noise(0)),
                ),
                SymptomPoint(SymptomType.FATIGUE, severity(4.0, 2.0, noise(1))),
            )
            val headache = severity(4.0, 1.5, noise(2))
            if (logged(4, 0.4)) symptoms.add(SymptomPoint(SymptomType.HEADACHE, headache))
            val walked = logged(5, 0.4)
            val sleptPoorly = logged(6, 0.3)
            val stressed = logged(7, 0.36)
            val stress = if (stressed) 7 + (rng.unit() * 4).toInt() else (rng.unit() * 7).toInt()
            Fixtures.snapshot(
                offset = offset, symptoms = symptoms, foodTags = food, activityType = if (walked) ActivityType.WALKING else null,
                sleepQuality = if (sleptPoorly) SleepQuality.POOR else SleepQuality.GOOD, stress = stress, mood = 1 + (rng.unit() * 5).toInt(),
            )
        }
    }

    private class Shares(val early: Double, val firm: Double, val pair: Double)

    private fun shares(days: Int, rho: Double = 0.0, followsWeek: Boolean = false, effect: Double, loggers: Int = 100): Shares {
        var early = 0
        var firm = 0
        var pair = 0
        for (logger in 1..loggers) {
            val snapshots = simulated(days, rho, followsWeek, effect, logger.toULong() * 104_729uL + days.toULong())
            val cards = CorrelationEngine.insights(snapshots, Fixtures.day(0))
            if (cards.any { it.signalKey.startsWith("emerging.") }) early += 1
            if (cards.any { !it.signalKey.startsWith("emerging.") }) firm += 1
            if (cards.any { it.signalKey.contains("food.caffeine") && it.signalKey.contains("pelvicPain") }) pair += 1
        }
        val n = loggers.toDouble()
        return Shares(early / n, firm / n, pair / n)
    }

    @Test
    fun whenDaysResembleTheDayBefore_chanceFindingsStayRare() {
        for (days in listOf(30, 60)) {
            val result = shares(days, rho = 0.7, effect = 0.0)
            println("PERSIST-NULL days=$days early=${result.early} firm=${result.firm}")
            assertTrue(result.early <= 0.05 && result.firm <= 0.05, "days=$days early=${result.early} firm=${result.firm}")
        }
    }

    @Test
    fun whenOnlyTheWeekendDiffers_chanceFindingsStayRare() {
        for (days in listOf(60, 120)) {
            val result = shares(days, followsWeek = true, effect = 0.0)
            println("WEEKEND-NULL days=$days early=${result.early} firm=${result.firm}")
            assertTrue(result.early <= 0.10 && result.firm <= 0.10, "days=$days early=${result.early} firm=${result.firm}")
        }
    }

    @Test
    fun aRealDifference_isStillFound_withAWeekendHabitAndWithPersistentDays() {
        val weekend = shares(60, followsWeek = true, effect = 3.0)
        val persistent = shares(60, rho = 0.5, effect = 3.0)
        println("REAL days=60 weekend=${weekend.pair} persistent=${persistent.pair}")
        assertTrue(weekend.pair >= 0.80, "${weekend.pair}")
        assertTrue(persistent.pair >= 0.60, "${persistent.pair}")
    }
}
