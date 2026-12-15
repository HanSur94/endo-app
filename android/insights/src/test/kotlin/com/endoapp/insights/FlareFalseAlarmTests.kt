// GitHub issue #23 — mirror of the Swift `FlareFalseAlarmTests`: how often does the early-warning card
// appear for someone whose symptoms are NOT changing, and is a sustained rise still noticed?
package com.endoapp.insights

import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.time.LocalDate

class FlareFalseAlarmTests {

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

    private fun snap(offset: Int, severity: Int): DaySnapshot = DaySnapshot.of(
        day = anchor.plusDays(offset.toLong()),
        symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, severity)),
    )

    private fun severity(level: Double, sd: Double, rng: Generator): Int =
        Math.rint(level + sd * rng.normal()).toInt().coerceIn(0, 10)

    private fun warned(history: List<DaySnapshot>, offset: Int): Boolean {
        val upTo = anchor.plusDays(offset.toLong())
        return FlareEngine.flareWarning(from = history.filter { !it.day.isAfter(upTo) }, asOf = upTo)
            .any { it.kind == InsightKind.FLARE && !it.isInsufficiencyNotice }
    }

    private fun falseAlarmWeekShare(level: Double, sd: Double, logRate: Double, seed: ULong): Double {
        val rng = Generator(seed)
        val total = 60 + 364
        val history = (0 until total).mapNotNull { index ->
            val s = severity(level, sd, rng)
            if (rng.unit() < logRate) snap(index - total + 1, s) else null
        }
        val weeks = (0 until 52).count { week -> (0 until 7).any { warned(history, -(week * 7 + it)) } }
        return weeks / 52.0
    }

    @Test
    fun steadyLogger_rarelySeesAWarning() {
        for ((level, sd, logRate) in listOf(Triple(5.0, 1.5, 1.0), Triple(4.0, 2.0, 1.0), Triple(6.0, 1.0, 0.85), Triple(3.0, 2.5, 0.9))) {
            val mean = (1..4).map { falseAlarmWeekShare(level, sd, logRate, (it * 7919).toULong()) }.average()
            println("FALSE-ALARM level=$level sd=$sd log=$logRate mean=$mean")
            assertTrue(mean <= 0.06, "A steady logger should see a warning in about 1 week in 20 at most; got $mean")
        }
    }

    private fun detectionShare(step: Double, sd: Double): Double {
        val seeds = (1..20).map { (it * 104_729).toULong() }
        val detected = seeds.count { seed ->
            val rng = Generator(seed)
            val total = 120
            val history = (0 until total).map { index ->
                val offset = index - total + 1
                snap(offset, severity(if (offset > -10) 4.0 + step else 4.0, sd, rng))
            }
            (-9..0).any { warned(history, it) }
        }
        return detected.toDouble() / seeds.size
    }

    @Test
    fun aSustainedRise_isStillNoticed() {
        val clear = detectionShare(step = 3.0, sd = 1.5)
        val moderate = detectionShare(step = 2.0, sd = 1.5)
        println("DETECTION step3=$clear step2=$moderate")
        assertTrue(clear >= 0.9, "A 3-point sustained rise should be noticed in most cases; got $clear")
        assertTrue(moderate >= 0.6, "A 2-point sustained rise should be noticed in most cases; got $moderate")
    }

    @Test
    fun oneOrTwoReadingsInAWeek_neverMakeAWarning() {
        val history = (-70..-8).map { snap(it, 3) } + listOf(-3, 0).map { snap(it, 9) }
        assertTrue(!warned(history, 0))
    }
}
