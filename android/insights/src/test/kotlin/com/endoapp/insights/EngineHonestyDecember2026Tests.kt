// EndoInsights (:insights) — tests for the December 2026 engine changes (GitHub issues #26, #27, #28, #30).
//
// The Kotlin mirror of `EndoInsights/Tests/EndoInsightsTests/EngineHonestyDecember2026Tests.swift`: the same
// fixtures and the same expectations, German checks included. The exact output of both engines on whole
// histories, in both languages, is compared by `GoldenVectorTests`.
package com.endoapp.insights

import com.endoapp.insights.l10n.PolicyLanguage
import com.endoapp.insights.l10n.forLanguage
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.math.abs

private val today: LocalDate = Fixtures.day(0)

private fun flagged(snap: DaySnapshot, suppressed: Boolean): DaySnapshot = DaySnapshot.of(
    day = snap.day, symptoms = snap.symptoms, pain = snap.pain, flow = snap.flow, clots = snap.clots,
    foodTags = snap.foodTags, activityType = snap.activityType, activityMinutes = snap.activityMinutes,
    activityIntensity = snap.activityIntensity, sleepHours = snap.sleepHours, sleepQuality = snap.sleepQuality,
    medicationsTaken = snap.medicationsTaken, tookPRN = snap.tookPRN, stress = snap.stress, mood = snap.mood,
    hasNote = snap.hasNote, suppressed = suppressed,
)

/** No forbidden term in either field, by the rules of the current language (`ForbiddenTerms.violation`
 *  hands German text to the German policy, as the gate does). */
private fun violation(insight: Insight): String? =
    ForbiddenTerms.violation(insight.headline) ?: ForbiddenTerms.violation(insight.detail)

/** The same, by the German policy itself (the Swift tests call `GermanForbiddenTerms.violation(in:)`). */
private fun germanViolation(insight: Insight): String? {
    val policy = ForbiddenTerms.forLanguage(PolicyLanguage.DE)
    return (policy.violation(insight.headline) ?: policy.violation(insight.detail))?.term
}

/** Regular 28-day cycles with a 3-day period: the offsets of the period days. */
private fun periodOffsets(first: Int, cycles: Int): Set<Int> {
    val out = HashSet<Int>()
    for (cycle in 0 until cycles) for (d in 0 until 3) out.add(first + cycle * 28 + d)
    return out
}

/** (factor without lag, target) of a correlation card. */
private fun pair(signalKey: String): String {
    val parts = signalKey.split(".").toMutableList()
    if (parts.first() == "emerging") parts.removeAt(0)
    parts.removeAt(0) // "correlation"
    parts.removeAll { it == "lag1" || it == "lag2" }
    return parts.joinToString(".")
}

// MARK: - #28 suppression as periods

class SuppressionPeriodTests {

    @Test
    fun periods_fromModeChanges() {
        val periods = SuppressionPeriod.periods(
            listOf(Fixtures.day(30) to true, Fixtures.day(0) to false, Fixtures.day(10) to true, Fixtures.day(20) to false),
        )
        assertEquals(
            listOf(SuppressionPeriod(Fixtures.day(10), Fixtures.day(19)), SuppressionPeriod(Fixtures.day(30), null)),
            periods,
        )
        assertTrue(SuppressionPeriod.periods(emptyList()).isEmpty())
        assertTrue(SuppressionPeriod.periods(listOf(Fixtures.day(3) to false)).isEmpty())
    }

    @Test
    fun periods_mergeAndAnswerDayQuestions() {
        val suppression = Suppression.of(
            listOf(
                SuppressionPeriod(Fixtures.day(10), Fixtures.day(15)),
                SuppressionPeriod(Fixtures.day(16), Fixtures.day(20)), // touches the first
                SuppressionPeriod(Fixtures.day(50), Fixtures.day(40)), // inverted: dropped
                SuppressionPeriod(Fixtures.day(60), null),
            ),
        )
        assertEquals(2, suppression.ranges.size)
        assertTrue(suppression.contains(Fixtures.day(10)))
        assertTrue(suppression.contains(Fixtures.day(20)))
        assertFalse(suppression.contains(Fixtures.day(21)))
        assertFalse(suppression.contains(Fixtures.day(45)))
        assertTrue(suppression.contains(Fixtures.day(900)))
        assertTrue(suppression.intersects(Fixtures.day(0), Fixtures.day(10)))
        assertFalse(suppression.intersects(Fixtures.day(21), Fixtures.day(59)))
        assertTrue(suppression.anyOnOrAfter(Fixtures.day(500)))
        assertFalse(Suppression.none.anyOnOrAfter(Fixtures.day(0)))
    }

    @Test
    fun perDayFlags_formPeriods_andAFlaggedLastDayStaysOpen() {
        val snaps = listOf(
            Fixtures.snapshot(offset = 0, stress = 1),
            Fixtures.snapshot(offset = 3, stress = 1, suppressed = true),
            Fixtures.snapshot(offset = 9, stress = 1, suppressed = true),
            Fixtures.snapshot(offset = 12, stress = 1),
            Fixtures.snapshot(offset = 20, stress = 1, suppressed = true),
        )
        val suppression = Suppression.ofFlags(snaps)
        assertEquals(
            listOf(Suppression.Range(Fixtures.day(3), Fixtures.day(9)), Suppression.Range(Fixtures.day(20), null)),
            suppression.ranges,
        )
        // The unlogged days between two flagged days belong to the period.
        assertTrue(suppression.contains(Fixtures.day(6)))
    }

    /** Four natural cycles, a suppression period with breakthrough bleeding, four natural cycles. */
    private fun historyWithAPeriodInTheMiddle(): Pair<List<DaySnapshot>, InsightsContext> {
        val periodDays = periodOffsets(first = -279, cycles = 4) + periodOffsets(first = -109, cycles = 4)
        val days = (-279..0).map { offset ->
            val inSuppression = offset in -179..-110
            val breakthrough = inSuppression && offset % 17 == 0
            Fixtures.snapshot(
                offset = offset,
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, 3)),
                flow = if (offset in periodDays) FlowIntensity.MEDIUM else if (breakthrough) FlowIntensity.LIGHT else null,
                stress = 3,
            )
        }
        return days to InsightsContext(suppression = listOf(SuppressionPeriod(Fixtures.day(-179), Fixtures.day(-110))))
    }

    @Test
    fun aPeriodInTheMiddle_keepsTheNaturalCyclesOnBothSides() {
        val (days, context) = historyWithAPeriodInTheMiddle()
        val model = CyclePhaseMapper.cycleModel(days, Suppression.of(context.suppression!!))
        assertNotNull(model)
        fun phase(offset: Int): CyclePhase? = CyclePhaseMapper.phase(Fixtures.day(offset), model!!.windows)
        assertEquals(CyclePhase.MENSTRUAL, phase(-279)) // before the period
        assertEquals(CyclePhase.MENSTRUAL, phase(-109)) // after it
        assertEquals(CyclePhase.MENSTRUAL, phase(-25))
        for (offset in -179..-110) assertNull(phase(offset), "suppressed day $offset has a phase")
        // The cycle that began at -195 has no natural end (its next start lies after the period): no windows.
        for (offset in -195..-180) assertNull(phase(offset), "day $offset lies in the bridged gap")
    }

    @Test
    fun aPeriodInTheMiddle_gatesTheBleedingTrendOnlyForWindowsThatTouchIt() {
        val (days, context) = historyWithAPeriodInTheMiddle()
        val all = InsightsEngine.insights(days, today, emptySet(), context)
        val bleedingWindows = all.filter { it.signalKey == "bleeding.frequency" }.map { it.window }.toSet()
        assertEquals(setOf(TrendWindow.LAST30, TrendWindow.LAST90), bleedingWindows)
        assertTrue(all.any { it.signalKey == "symptom.pelvicPain.severity" && it.window == TrendWindow.ALL_TIME })
    }

    @Test
    fun suppressedDays_areLeftOutOfTheBleedingTarget() {
        val (days, context) = historyWithAPeriodInTheMiddle()
        val sorted = days.sortedBy { it.day }
        val table = CorrelationEngine.DayTable(sorted, Suppression.of(context.suppression!!))
        assertEquals(70, table.bleedingObserved.count { !it })
        assertTrue(CorrelationEngine.DayTable(sorted).bleedingObserved.all { it })
    }

    @Test
    fun explicitPeriods_replaceThePerDayFlags() {
        // Every day flagged (how the app calls the engine today), but the context says "never suppressed".
        val flaggedDays = Fixtures.regularCycleFixture().map { flagged(it, suppressed = true) }
        val asOf = Fixtures.day(21)
        val legacy = InsightsEngine.insights(flaggedDays, asOf, emptySet())
        assertFalse(legacy.any { it.kind == InsightKind.CYCLE_PHASE })
        assertFalse(legacy.any { it.signalKey == "bleeding.frequency" })
        val natural = InsightsEngine.insights(flaggedDays, asOf, emptySet(), InsightsContext(suppression = emptyList()))
        assertEquals(InsightsEngine.insights(Fixtures.regularCycleFixture(), asOf, emptySet()), natural)
        assertTrue(natural.any { it.kind == InsightKind.CYCLE_PHASE })
    }

    @Test
    fun aSuppressedUser_keepsTheFlareCardAndTheRecommendations() {
        val rising = Fixtures.risingFlareFixture()
        val plain = FlareEngine.flareWarning(rising, today)
        val flaggedCards = FlareEngine.flareWarning(rising.map { flagged(it, suppressed = true) }, today)
        assertTrue(plain.isNotEmpty())
        assertEquals(plain, flaggedCards)

        val recs = RecommendationsEngine.recommendations(Fixtures.suppressedUserCorrelationFixture(), today)
        assertTrue(recs.isNotEmpty())
        assertTrue(recs.none { it.signalKey.contains("cyclePhase") || it.signalKey.endsWith(".bleeding") })
    }

    @Test
    fun whileSuppressed_theFlareCardHasNoCycleNotch() {
        val days = Fixtures.flareProximityFixture(extraHigherPhaseDays = true)
        val natural = FlareEngine.flareWarning(days, today)
        val lastStart = days.filter { it.flow != null }.maxOf { it.day }
        val suppressed = FlareEngine.flareWarning(
            days, today, null, Suppression.of(listOf(SuppressionPeriod(lastStart.minusDays(3), null))),
        )
        assertEquals(1, natural.size)
        assertEquals(1, suppressed.size)
        assertTrue(natural[0].confidence >= suppressed[0].confidence)
        assertFalse(suppressed[0].detail.contains("cycle phase"), suppressed[0].detail)
    }
}

// MARK: - #27 confounding and small samples

class ConfoundingTests {

    @Test
    fun absentOnlyWhenTheFactorsPartOfTheLogWasUsed() {
        val symptomOnly = Fixtures.snapshot(
            offset = 0, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, 3)), flow = FlowIntensity.LIGHT, hasNote = true,
        )
        val lifestyle = Fixtures.snapshot(offset = 1, sleepQuality = SleepQuality.GOOD)
        val walked = Fixtures.snapshot(offset = 2, activityType = ActivityType.WALKING)
        val factors = listOf(
            Factor.ActivityPresent, Factor.Activity(ActivityType.CARDIO), Factor.MedicationTaken, Factor.PrnTaken,
            Factor.Food(FoodTag.DAIRY),
        )
        for (factor in factors) assertEquals(FactorState.UNOBSERVED, Factor.stateOf(factor, symptomOnly), factor.key)
        assertEquals(FactorState.ABSENT, Factor.stateOf(Factor.ActivityPresent, lifestyle))
        assertEquals(FactorState.ABSENT, Factor.stateOf(Factor.Activity(ActivityType.CARDIO), lifestyle))
        assertEquals(FactorState.ABSENT, Factor.stateOf(Factor.MedicationTaken, lifestyle))
        assertEquals(FactorState.ABSENT, Factor.stateOf(Factor.PrnTaken, lifestyle))
        assertEquals(FactorState.UNOBSERVED, Factor.stateOf(Factor.Food(FoodTag.DAIRY), lifestyle))
        assertEquals(FactorState.ABSENT, Factor.stateOf(Factor.Activity(ActivityType.CARDIO), walked))
        assertEquals(FactorState.PRESENT, Factor.stateOf(Factor.Activity(ActivityType.WALKING), walked))
        assertEquals(FactorState.ABSENT, Factor.stateOf(Factor.MedicationTaken, walked))
        // The food list was filled in and holds no dairy → absent.
        assertEquals(
            FactorState.ABSENT,
            Factor.stateOf(Factor.Food(FoodTag.DAIRY), Fixtures.snapshot(offset = 3, foodTags = listOf(FoodTag.CAFFEINE))),
        )
    }

    // MARK: Exact tests against brute force

    private fun subsets(n: Int, k: Int): List<List<Int>> {
        if (k == 0) return listOf(emptyList())
        if (n < k) return emptyList()
        return subsets(n - 1, k) + subsets(n - 1, k - 1).map { it + (n - 1) }
    }

    private fun bruteForceRankP(strata: List<CorrelationStats.RankStratum>): Double {
        var outcomes = listOf(0.0 to 1.0)
        var observed = 0.0
        var pairs = 0.0
        for (stratum in strata) {
            val pooled = stratum.present + stratum.absent
            val m = stratum.present.size
            val picks = subsets(pooled.size, m)
            val next = mutableListOf<Pair<Double, Double>>()
            for ((u0, weight) in outcomes) {
                for (pick in picks) {
                    val chosen = pick.toSet()
                    val present = pick.map { pooled[it] }
                    val absent = pooled.indices.filter { it !in chosen }.map { pooled[it] }
                    val u = CorrelationStats.rankSummary(present, absent)?.u ?: 0.0
                    next.add((u0 + u) to (weight / picks.size))
                }
            }
            outcomes = next
            observed += CorrelationStats.rankSummary(stratum.present, stratum.absent)?.u ?: 0.0
            pairs += (m * stratum.absent.size).toDouble()
        }
        val distance = abs(observed - pairs / 2)
        return outcomes.filter { abs(it.first - pairs / 2) >= distance - 1e-9 }.sumOf { it.second }
    }

    @Test
    fun exactRankTest_knownValue_completeSeparation() {
        // 3 against 4 with no overlap: 2 of the C(7,3) = 35 relabellings are this extreme.
        val stratum = CorrelationStats.RankStratum(listOf(1.0, 2.0, 3.0), listOf(4.0, 5.0, 6.0, 7.0))
        assertEquals(2.0 / 35.0, CorrelationStats.exactRankP(listOf(stratum)), 1e-12)
        assertEquals(2.0 / 35.0, CorrelationStats.stratifiedRankP(listOf(stratum)), 1e-12)
        // The normal approximation says 0.034 here: too small.
        assertTrue(CorrelationStats.mannWhitneyP(listOf(1.0, 2.0, 3.0), listOf(4.0, 5.0, 6.0, 7.0)) < 0.04)
    }

    @Test
    fun exactRankTest_matchesBruteForce_withTiesAndStrata() {
        var state = 202612uL
        fun next(): ULong {
            state += 0x9E3779B97F4A7C15uL
            var z = state
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            return z xor (z shr 31)
        }
        repeat(60) {
            val strataCount = 1 + (next() % 2uL).toInt()
            val strata = (0 until strataCount).map {
                val m = 1 + (next() % 4uL).toInt()
                val n = 1 + (next() % 4uL).toInt()
                CorrelationStats.RankStratum(
                    present = (0 until m).map { (next() % 5uL).toDouble() },
                    absent = (0 until n).map { (next() % 5uL).toDouble() },
                )
            }
            val exact = CorrelationStats.exactRankP(strata)
            assertEquals(bruteForceRankP(strata), exact, 1e-9)
            assertTrue(exact > 0 && exact <= 1)
        }
    }

    @Test
    fun doubledUDistribution_sumsToOne_andIsSymmetricWithoutTies() {
        val distribution = CorrelationStats.doubledUDistribution(listOf(1.0, 3.0, 5.0, 7.0), listOf(2.0, 4.0, 6.0, 8.0, 10.0))
        assertEquals(1.0, distribution.sum(), 1e-12)
        assertEquals(2 * 4 * 5 + 1, distribution.size)
        for (index in distribution.indices) {
            assertEquals(distribution[index], distribution[distribution.size - 1 - index], 1e-12)
        }
    }

    @Test
    fun largeSamples_keepTheNormalApproximation_bitForBit() {
        val present = (0 until 15).map { (it % 7).toDouble() }
        val absent = (0 until 50).map { ((it * 3) % 8).toDouble() }
        val stratum = listOf(CorrelationStats.RankStratum(present, absent))
        assertEquals(CorrelationStats.mannWhitneyP(present, absent), CorrelationStats.stratifiedRankP(stratum))
        assertEquals(CorrelationStats.cliffsDelta(present, absent), CorrelationStats.stratifiedRanks(stratum)?.delta)
        assertEquals(CorrelationStats.meanDifference(present, absent), CorrelationStats.stratifiedMeanDifference(stratum))
    }

    @Test
    fun stratifiedTables_oneStratumIsFisher_twoStrataMatchBruteForce() {
        val one = listOf(CorrelationStats.TableStratum(6, 2, 1, 9))
        assertEquals(CorrelationStats.fisherExactTwoTailed(6, 2, 1, 9), CorrelationStats.stratifiedExactTableP(one))
        assertEquals(CorrelationStats.riskDifference(6, 2, 1, 9), CorrelationStats.stratifiedRiskDifference(one))
        assertEquals(CorrelationStats.riskRatio(6, 2, 1, 9), CorrelationStats.stratifiedRiskRatio(one))

        val strata = listOf(CorrelationStats.TableStratum(3, 1, 1, 4), CorrelationStats.TableStratum(2, 2, 0, 5))
        fun choose(n: Int, k: Int): Double =
            if (k < 0 || k > n) 0.0 else (0 until k).fold(1.0) { acc, i -> acc * (n - i).toDouble() / (i + 1).toDouble() }
        fun probability(t: CorrelationStats.TableStratum, a: Int): Double {
            val c1 = t.a + t.c
            return choose(t.factorDays, a) * choose(t.otherDays, c1 - a) / choose(t.total, c1)
        }
        val bySum = HashMap<Int, Double>()
        for (a1 in 0..strata[0].factorDays) for (a2 in 0..strata[1].factorDays) {
            bySum[a1 + a2] = (bySum[a1 + a2] ?: 0.0) + probability(strata[0], a1) * probability(strata[1], a2)
        }
        val observed = bySum[strata[0].a + strata[1].a] ?: 0.0
        val brute = bySum.values.filter { it <= observed * (1 + 1e-7) }.sum()
        assertEquals(brute, CorrelationStats.stratifiedExactTableP(strata), 1e-9)
        // Mantel–Haenszel by hand: weights 4·5/9 and 4·5/9.
        assertEquals(((0.75 - 0.2) + (0.5 - 0.0)) / 2, CorrelationStats.stratifiedRiskDifference(strata)!!, 1e-12)
        // A stratum with only one group says nothing and is left out.
        val lopsided = strata + CorrelationStats.TableStratum(4, 4, 0, 0)
        assertEquals(CorrelationStats.stratifiedExactTableP(strata), CorrelationStats.stratifiedExactTableP(lopsided))
    }

    // MARK: The confounding itself

    /** Six regular cycles. Pain is high in the luteal days and low otherwise, whatever was eaten; dairy is
     *  logged on three of four luteal days and on few other days. */
    private fun dairyOnlyInTheLutealPhase(): List<DaySnapshot> {
        val periodDays = periodOffsets(first = -167, cycles = 6)
        return (-167..0).map { offset ->
            val cycleDay = (offset + 167) % 28
            val luteal = cycleDay >= 17
            val dairy = if (luteal) cycleDay % 4 != 0 else cycleDay % 7 == 5
            Fixtures.snapshot(
                offset = offset,
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (luteal) 7 else 2)),
                flow = if (offset in periodDays) FlowIntensity.MEDIUM else null,
                foodTags = listOf(if (dairy) FoodTag.DAIRY else FoodTag.OTHER),
            )
        }
    }

    @Test
    fun aFactorThatOnlyFollowsThePhase_isNotAFinding() {
        val days = dairyOnlyInTheLutealPhase()
        val cards = CorrelationEngine.insights(days, today)
        assertFalse(cards.any { it.signalKey.contains("food.") && it.signalKey.contains("pelvicPain") }, "${cards.map { it.signalKey }}")
        assertTrue(cards.any { it.signalKey == "correlation.cyclePhase.luteal.symptom.pelvicPain" }, "${cards.map { it.signalKey }}")

        // The same days WITHOUT any bleeding (no cycle model, one stratum): the food pair is found.
        val noCycle = days.map { DaySnapshot.of(day = it.day, symptoms = it.symptoms, foodTags = it.foodTags) }
        val unstratified = CorrelationEngine.insights(noCycle, today)
        assertTrue(unstratified.any { it.signalKey.startsWith("correlation.food.dairy") && it.signalKey.endsWith("symptom.pelvicPain") })
    }

    @Test
    fun aFindingComparedWithinPhases_saysSo_inBothLanguages() {
        val periodDays = periodOffsets(first = -167, cycles = 6)
        val days = (-167..0).map { offset ->
            val dairy = (offset + 167) % 3 == 0
            Fixtures.snapshot(
                offset = offset,
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (dairy) 7 else 3)),
                flow = if (offset in periodDays) FlowIntensity.MEDIUM else null,
                foodTags = listOf(if (dairy) FoodTag.DAIRY else FoodTag.OTHER),
            )
        }
        for (language in InsightLanguage.entries) {
            InsightLanguage.withLanguage(language) {
                val german = language == InsightLanguage.DE
                val card = CorrelationEngine.insights(days, today).first { it.signalKey == "correlation.food.dairy.symptom.pelvicPain" }
                assertTrue(
                    card.detail.contains(if (german) "innerhalb derselben geschätzten Zyklusphase" else "within the same estimated cycle phase"),
                    card.detail,
                )
                assertTrue(card.detail.contains(if (german) "An den Tagen, an denen du" else "Among the days you logged"), card.detail)
                assertNull(violation(card), "$language: ${card.detail}")
                if (german) assertNull(germanViolation(card), card.detail)
            }
        }
    }

    @Test
    fun atMostOneCardPerFactorAndTarget() {
        val fixtures = listOf(Fixtures.strongAssociationFixture(), Fixtures.twoFactorsSameBleedingTargetFixture(), dairyOnlyInTheLutealPhase())
        var seen = 0
        for (days in fixtures) {
            val cards = CorrelationEngine.insights(days, today)
            val pairs = cards.map { pair(it.signalKey) }
            assertEquals(pairs.toSet().size, pairs.size, "${cards.map { it.signalKey }}")
            seen += cards.size
        }
        assertTrue(seen > 2)
        val strong = CorrelationEngine.insights(Fixtures.strongAssociationFixture(), today)
        assertEquals(1, strong.count { pair(it.signalKey) == "food.dairy.symptom.pelvicPain" })
    }

    @Test
    fun anyActivityAndTheOneActivity_areOneFinding() {
        val days = (0 until 60).map { i ->
            val walked = i % 2 == 0
            Fixtures.snapshot(
                offset = -i, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, if (walked) 2 else 7)),
                activityType = if (walked) ActivityType.WALKING else null, sleepQuality = SleepQuality.GOOD,
            )
        }
        val cards = CorrelationEngine.insights(days, today)
        assertEquals(1, cards.count { it.signalKey.contains("activity.") && it.signalKey.endsWith("symptom.fatigue") }, "${cards.map { it.signalKey }}")
    }

    @Test
    fun aSymptomLoggedEveryDay_isNoPhaseAssociation_oneLoggedInOnePhaseIs() {
        val periodDays = periodOffsets(first = -167, cycles = 6)
        val days = (-167..0).map { offset ->
            val luteal = (offset + 167) % 28 >= 17
            val symptoms = mutableListOf(SymptomPoint(SymptomType.FATIGUE, 4)) // every day
            if (luteal) symptoms.add(SymptomPoint(SymptomType.HEADACHE, 5))
            Fixtures.snapshot(offset = offset, symptoms = symptoms, flow = if (offset in periodDays) FlowIntensity.MEDIUM else null)
        }
        val cards = CyclePhaseMapper.insights(days, today)
        assertFalse(cards.any { it.signalKey.endsWith("symptom.fatigue") })
        val headache = cards.filter { it.signalKey.endsWith("symptom.headache") }
        assertEquals(listOf("cyclePhase.luteal.symptom.headache"), headache.map { it.signalKey })
        assertTrue(headache[0].detail.contains("compared with 0 of"), headache[0].detail)
        assertTrue(headache[0].sampleSize >= CyclePhaseMapper.minLoggedInPhase)
        assertEquals(CyclePhaseMapper.minLoggedInPhase, HonestyGate.minSample(InsightKind.CYCLE_PHASE))
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            val german = CyclePhaseMapper.insights(days, today)
            assertEquals(cards.map { it.signalKey }, german.map { it.signalKey })
            for (card in german) assertNull(germanViolation(card), card.detail)
        }
    }

    @Test
    fun directionBand_isFivePercentOfTheScale() {
        assertEquals(TrendsEngine.directionBand, TrendsEngine.directionBand(TrendsEngine.tenPointScaleRange))
        assertEquals(0.2, TrendsEngine.directionBand(TrendsEngine.moodScaleRange), 1e-12)

        val days = mutableListOf<DaySnapshot>()
        for (i in 0 until 7) days.add(Fixtures.snapshot(offset = -i, stress = if (i < 3) 6 else 5, mood = if (i < 3) 4 else 3))
        for (i in 7 until 14) days.add(Fixtures.snapshot(offset = -i, stress = 5, mood = 3))
        val trends = TrendsEngine.trends(days, today).filter { it.window == TrendWindow.LAST7 }
        val mood = trends.first { it.signalKey == "factor.mood.mean" }
        val stress = trends.first { it.signalKey == "factor.stress.mean" }
        assertTrue(mood.detail.contains("higher than the prior period"), mood.detail)
        assertTrue(stress.detail.contains("about the same as the prior period"), stress.detail)
    }
}

// MARK: - #26 the day before and two days before

class LaggedAssociationTests {

    /** Dairy on every third day; pelvic pain is high the day AFTER a dairy day and low otherwise. */
    private fun painTheDayAfterDairy(count: Int = 90): List<DaySnapshot> = (0 until count).map { i ->
        Fixtures.snapshot(
            offset = i - count + 1,
            symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i % 3 == 1) 7 else 2)),
            foodTags = listOf(if (i % 3 == 0) FoodTag.DAIRY else FoodTag.OTHER),
        )
    }

    @Test
    fun theDayAfter_isFound_keyed_andWordedAsADescription() {
        val cards = CorrelationEngine.insights(painTheDayAfterDairy(), today)
        val card = cards.firstOrNull { it.signalKey == "correlation.food.dairy.lag1.symptom.pelvicPain" }
        assertNotNull(card, "${cards.map { it.signalKey }}")
        assertEquals("Higher pelvic pain severity possibly associated with logging dairy the day before", card!!.headline)
        assertTrue(card.detail.contains("the day after you logged dairy"), card.detail)
        assertTrue(card.detail.contains("a descriptive co-occurrence only"))
        assertNull(violation(card))
        assertEquals(1, cards.count { pair(it.signalKey) == "food.dairy.symptom.pelvicPain" })
    }

    @Test
    fun everyLag_isWorded_andPassesTheClaimsRules() {
        val lagsSeen = HashSet<Int>()
        for (shift in 0..2) {
            val days = (0 until 90).map { i ->
                Fixtures.snapshot(
                    offset = i - 89,
                    symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i % 3 == shift) 7 else 2)),
                    foodTags = listOf(if (i % 3 == 0) FoodTag.DAIRY else FoodTag.OTHER),
                )
            }
            for (card in CorrelationEngine.insights(days, today)) {
                assertNull(violation(card), "${card.headline} / ${card.detail}")
                lagsSeen.add(if (card.signalKey.contains(".lag1.")) 1 else if (card.signalKey.contains(".lag2.")) 2 else 0)
            }
        }
        assertEquals(setOf(0, 1, 2), lagsSeen)
    }

    @Test
    fun germanWording_ofEveryLag_passesTheGermanRules() {
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            val lagsSeen = HashSet<Int>()
            for (shift in 0..2) {
                // The pain follows dairy by `shift` days.
                val days = (0 until 90).map { i ->
                    Fixtures.snapshot(
                        offset = i - 89,
                        symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i % 3 == shift) 7 else 2)),
                        foodTags = listOf(if (i % 3 == 0) FoodTag.DAIRY else FoodTag.OTHER),
                    )
                }
                for (card in CorrelationEngine.insights(days, today)) {
                    assertNull(germanViolation(card), "${card.headline} / ${card.detail}")
                    assertNull(violation(card), "${card.headline} / ${card.detail}")
                    lagsSeen.add(if (card.signalKey.contains(".lag1.")) 1 else if (card.signalKey.contains(".lag2.")) 2 else 0)
                }
            }
            assertEquals(setOf(0, 1, 2), lagsSeen)
        }
    }

    @Test
    fun aLaggedFinding_isNoRecommendation() {
        val days = painTheDayAfterDairy()
        val analysis = CorrelationEngine.analyze(days, today)
        assertTrue(analysis.findings.any { it.lagDays > 0 })
        val recs = RecommendationsEngine.recommendations(days, today, analysis.findings, null)
        assertTrue(recs.none { it.signalKey.contains("lag") }, "${recs.map { it.signalKey }}")
        val all = InsightsEngine.insights(days, today, emptySet())
        assertTrue(all.none { it.kind == InsightKind.RECOMMENDATION && it.signalKey.contains("lag") })
    }

    /** The Swift suite checks its day index directly; this engine looks the earlier day up inline, so the
     *  rule is checked through the output: with a log on every second day there is no "day before". */
    @Test
    fun aDayWithoutASnapshotBefore_isUnobservedForTheLag() {
        val days = (0 until 90).map { i ->
            Fixtures.snapshot(
                offset = 2 * (i - 89),
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i % 3 == 1) 7 else 2)),
                foodTags = listOf(if (i % 3 == 0) FoodTag.DAIRY else FoodTag.OTHER),
            )
        }
        val keys = CorrelationEngine.insights(days, today).map { it.signalKey }
        assertTrue(keys.none { it.contains(".lag1.") }, "$keys")
        assertTrue("correlation.food.dairy.lag2.symptom.pelvicPain" in keys, "$keys")
    }

    /** Medication and as-needed doses are not factors of the correlation engine at all, and the phase is
     *  not shifted: no lagged card may name one. Checked on the fixtures with findings. */
    @Test
    fun lags_areNotTestedForThePhaseOrForMedication() {
        val histories = listOf(
            painTheDayAfterDairy(), Fixtures.strongAssociationFixture(), Fixtures.twoFactorsSameBleedingTargetFixture(),
            Fixtures.flareProximityFixture(extraHigherPhaseDays = true), Fixtures.regularCycleFixture(),
        )
        for (days in histories) {
            val asOf = days.maxOf { it.day }
            for (card in CorrelationEngine.insights(days, asOf).filter { it.signalKey.contains(".lag") }) {
                assertFalse(
                    card.signalKey.contains("cyclePhase") || card.signalKey.contains("medication") || card.signalKey.contains("prn"),
                    card.signalKey,
                )
            }
        }
    }
}

// MARK: - #30 medications, pain regions, sleep hours, activity minutes, clots

class LoggedDataEngineTests {

    private val medication: UUID = UUID.fromString("0A000000-0000-4000-8000-00000000000A")

    /** 80 days of pelvic pain: 6 before the first logged day of the medication, 4 from then on. */
    private fun medicationHistory(firstLogged: Int = -39): List<DaySnapshot> = (-79..0).map { offset ->
        Fixtures.snapshot(
            offset = offset,
            symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (offset < firstLogged) 6 else 4)),
            medicationsTaken = if (offset >= firstLogged) listOf(medication) else emptyList(),
        )
    }

    private fun cards(days: List<DaySnapshot>, names: Map<UUID, String> = emptyMap()): List<Insight> =
        InsightsEngine.insights(days, today, emptySet(), InsightsContext(medicationNames = names))

    @Test
    fun medication_beforeAndAfterTheFirstLoggedDay_describesTwoAverages() {
        val key = "medication.${medication.toString().lowercase()}.beforeAfter"
        val card = cards(medicationHistory(), mapOf(medication to "Demo tablet")).first { it.signalKey == key }
        assertEquals(InsightKind.TREND, card.kind)
        assertEquals(TrendWindow.ALL_TIME, card.window)
        assertEquals("Pelvic pain severity before and after you first logged Demo tablet", card.headline)
        assertTrue(card.detail.contains("averaged 6.0 across 30 logged days in the 30 days before you first logged Demo tablet"), card.detail)
        assertTrue(card.detail.contains("and 4.0 across 30 logged days in the 30 days from that day on"))
        assertTrue(card.detail.contains("says nothing about the medication itself"))
        assertEquals(60, card.sampleSize)
    }

    @Test
    fun medication_withoutAName_isNumbered_andTheNameNeverReachesTheClaimsScan() {
        val unnamed = cards(medicationHistory()).first { it.signalKey.startsWith("medication.") }
        assertTrue(unnamed.headline.endsWith("you first logged Medication 1"), unnamed.headline)
        assertFalse(unnamed.headline.contains(LoggedDataEngine.placeholderOpen))
        val named = cards(medicationHistory(), mapOf(medication to "  Cure-all\nforte  ")).first { it.signalKey.startsWith("medication.") }
        assertTrue(named.headline.endsWith("you first logged Cure-allforte"), named.headline)
        val cut = cards(medicationHistory(), mapOf(medication to "x".repeat(200))).first { it.signalKey.startsWith("medication.") }
        assertTrue(cut.headline.endsWith(" " + "x".repeat(LoggedDataEngine.maxNameLength)))
        for (card in LoggedDataEngine.insights(medicationHistory(), today)) assertNull(violation(card), card.detail)
    }

    @Test
    fun medication_needsBothWindowsComplete_andEnoughReadings() {
        assertTrue(cards(medicationHistory(firstLogged = -10)).none { it.signalKey.startsWith("medication.") })
        assertTrue(cards(medicationHistory(firstLogged = -79)).none { it.signalKey.startsWith("medication.") })
        val sparse = medicationHistory().filter { ChronoUnit.DAYS.between(today, it.day) >= -43 }
        assertTrue(cards(sparse).none { it.signalKey.startsWith("medication.") })
    }

    @Test
    fun medication_cardsAreCapped_newestFirst() {
        val ids = (1..5).map { UUID.fromString("0B000000-0000-4000-8000-00000000000$it") }
        val days = (-160..0).map { offset ->
            Fixtures.snapshot(
                offset = offset, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, 5)),
                medicationsTaken = ids.filterIndexed { index, _ -> offset >= -100 + 10 * (index + 1) },
            )
        }
        val cards = LoggedDataEngine.medicationCards(days, today)
        assertEquals(LoggedDataEngine.medicationLimit, cards.size)
        assertEquals(
            listOf(ids[4], ids[3], ids[2]).map { "medication.${it.toString().lowercase()}.beforeAfter" },
            cards.map { it.signalKey },
        )
        assertEquals(
            listOf("Medication 5", "Medication 4", "Medication 3"),
            LoggedDataEngine.resolveNames(cards, emptyMap()).map { it.headline.takeLast(12) },
        )
    }

    /** Bleeding on five days of every 28, clots on the first [clots] of them. */
    private fun bleedingHistory(cycles: Int, clots: Int): List<DaySnapshot> = (0 until cycles * 28).map { back ->
        val day = 27 - back % 28 // the last period began 27 days ago
        Fixtures.snapshot(offset = -back, flow = if (day < 5) FlowIntensity.MEDIUM else null, clots = day < clots, stress = 3)
    }

    private fun clots(days: List<DaySnapshot>, periods: List<SuppressionPeriod>? = null): List<Insight> =
        InsightsEngine.insights(days, today, emptySet(), InsightsContext(suppression = periods))
            .filter { it.signalKey == "bleeding.clots.frequency" }

    @Test
    fun clots_loggedOnXOfTheLastBleedingDays() {
        val card = clots(bleedingHistory(cycles = 4, clots = 2)).single()
        assertEquals(InsightKind.TREND, card.kind)
        assertEquals(TrendWindow.ALL_TIME, card.window)
        assertEquals(10, card.sampleSize)
        assertTrue(card.points.isEmpty())
        assertEquals("Clots logged on 4 of the last 10 bleeding days", card.headline)
        assertEquals(
            "You logged clots on 4 of your last 10 bleeding days and on 4 of the 10 bleeding days before." +
                " On the other bleeding days, nothing was logged about clots.",
            card.detail,
        )
        // One period: no days before to compare with, and with an entry on every day no "other" days.
        assertEquals("You logged clots on 5 of your last 5 bleeding days.", clots(bleedingHistory(cycles = 1, clots = 5)).single().detail)
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            val german = clots(bleedingHistory(cycles = 4, clots = 2)).single()
            assertEquals("Blutklümpchen an 4 der letzten 10 Blutungstage eingetragen", german.headline)
            assertEquals(
                "Du hast Blutklümpchen an 4 deiner letzten 10 Blutungstage eingetragen und an 4 der 10 Blutungstage davor." +
                    " An den anderen Blutungstagen ist nichts zu Blutklümpchen eingetragen.",
                german.detail,
            )
        }
    }

    @Test
    fun clots_needAnEntryAndFiveBleedingDays() {
        // No clots entry is not "no clots": no card.
        assertTrue(clots(bleedingHistory(cycles = 4, clots = 0)).isEmpty())
        // Four bleeding days are too few.
        assertTrue(clots((0 until 4).map { Fixtures.snapshot(offset = -it, flow = FlowIntensity.HEAVY, clots = true) }).isEmpty())
        // Clots without logged bleeding are not a bleeding day.
        assertTrue(clots((0 until 10).map { Fixtures.snapshot(offset = -it, clots = true) }).isEmpty())
    }

    @Test
    fun clots_countOnlySinceTheLastSuppressionPeriod() {
        val days = bleedingHistory(cycles = 4, clots = 2)
        // Suppressed today: no card.
        assertTrue(clots(days, listOf(SuppressionPeriod(Fixtures.day(-10)))).isEmpty())
        // A period between the third-last and the second-last bleeding: ten bleeding days since then.
        val since = clots(days, listOf(SuppressionPeriod(Fixtures.day(-70), Fixtures.day(-60)))).single()
        assertEquals(
            "You logged clots on 4 of your last 10 bleeding days. On the other bleeding days, nothing was logged about clots.",
            since.detail,
        )
        // It ended after the last bleeding: nothing to describe yet.
        assertTrue(clots(days, listOf(SuppressionPeriod(Fixtures.day(-20), Fixtures.day(-2)))).isEmpty())
        // The per-day flags work the same way.
        assertTrue(clots(days.map { flagged(it, true) }).isEmpty())
    }

    @Test
    fun painRegion_loggedOnXOfTheLast30Days() {
        val days = (-59..0).map { offset ->
            val pain = mutableListOf<PainPoint>()
            if (offset > -30 && offset % 3 == 0) pain.add(PainPoint(BodyRegion.LOWER_BACK, 6)) // 10 days
            if (offset <= -30 && offset % 10 == 0) pain.add(PainPoint(BodyRegion.LOWER_BACK, 2)) // 3 days before
            if (offset > -30 && offset % 15 == 0) pain.add(PainPoint(BodyRegion.HIPS, null)) // 2 days: below the floor
            Fixtures.snapshot(offset = offset, pain = pain, stress = 2)
        }
        val cards = LoggedDataEngine.resolveNames(LoggedDataEngine.regionCards(days, today), emptyMap())
        assertEquals(listOf("pain.lowerBack.frequency"), cards.map { it.signalKey })
        val card = cards[0]
        assertEquals(TrendWindow.LAST30, card.window)
        assertEquals(10, card.sampleSize)
        assertEquals("Lower back: pain logged on 10 of the last 30 days", card.headline)
        assertEquals(
            "You marked this area on 10 of the last 30 days and on 3 of the 30 days before. " +
                "The marked severity averaged 6.0 across 10 days with a severity.",
            card.detail,
        )
        val short = days.filter { it.day > Fixtures.day(-30) }
        assertFalse(LoggedDataEngine.regionCards(short, today)[0].detail.contains("days before"))
    }

    @Test
    fun everyRegionName_passesTheClaimsRules_inBothLanguages() {
        for (language in InsightLanguage.entries) {
            InsightLanguage.withLanguage(language) {
                for (region in BodyRegion.entries) {
                    val days = (-40..0).map { Fixtures.snapshot(offset = it, pain = listOf(PainPoint(region, 4))) }
                    val cards = LoggedDataEngine.regionCards(days, today)
                    assertEquals(1, cards.size)
                    // The sentence around the name passes the rules; the name itself is put in after the
                    // gate ("Shoulder" contains "should", which the scan forbids in engine sentences).
                    assertNull(violation(cards[0]), "$language $region: ${cards[0].headline} / ${cards[0].detail}")
                    if (language == InsightLanguage.DE) assertNull(germanViolation(cards[0]), "$region: ${cards[0].headline}")
                    assertEquals(1, HonestyGate.apply(cards, emptySet()).size, "$language $region must not be dropped by the gate")
                    val shown = LoggedDataEngine.resolveNames(cards, emptyMap())[0]
                    assertTrue(shown.headline.startsWith(region.displayName + ":"), shown.headline)
                    assertTrue(shown.headline.startsWith(ExploreSeriesCatalog.regionLabel(region) + ":"), shown.headline)
                }
            }
        }
    }

    /** Fatigue is higher after short nights. */
    private fun sleepAndActivityHistory(): List<DaySnapshot> = (0 until 45).map { i ->
        val hours = listOf(5.0, 7.0, 9.0)[i % 3]
        val minutes = listOf(20.0, 45.0, 90.0)[(i / 3) % 3]
        Fixtures.snapshot(
            offset = -i, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, if (hours < 6) 7 else if (hours <= 8) 5 else 3)),
            activityType = ActivityType.WALKING, activityMinutes = minutes, sleepHours = hours,
        )
    }

    @Test
    fun sleepHours_inThreeBands() {
        val cards = LoggedDataEngine.bandCards(sleepAndActivityHistory())
        val sleep = cards.first { it.signalKey == "sleep.hours.bands.symptom.fatigue" }
        assertEquals("Fatigue severity by hours of sleep", sleep.headline)
        assertTrue(
            sleep.detail.startsWith(
                "Average severity was 7.0 across 15 days with under 6 hours of sleep, " +
                    "5.0 across 15 days with 6 to 8 hours of sleep and 3.0 across 15 days with over 8 hours of sleep.",
            ),
            sleep.detail,
        )
        assertEquals(InsightConfidence.MEDIUM, sleep.confidence)
        assertEquals(45, sleep.sampleSize)
        assertTrue(cards.none { it.signalKey.startsWith("activity.minutes.bands") })
    }

    @Test
    fun bands_needTwoGroupsOfFiveDays_andADifferenceOfAPoint() {
        val oneBand = (0 until 12).map { i ->
            Fixtures.snapshot(offset = -i, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, 5)), sleepHours = if (i < 3) 5.0 else 7.0)
        }
        assertTrue(LoggedDataEngine.bandCards(oneBand).isEmpty())
        val flat = (0 until 20).map { i ->
            Fixtures.snapshot(offset = -i, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, 5)), sleepHours = if (i % 2 == 0) 5.0 else 7.0)
        }
        assertTrue(LoggedDataEngine.bandCards(flat).isEmpty())
        val edges = (0 until 20).map { i ->
            Fixtures.snapshot(
                offset = -i, symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, if (i % 2 == 0) 8 else 2)),
                activityType = ActivityType.WALKING, activityMinutes = if (i % 2 == 0) 30.0 else 61.0,
                sleepHours = if (i % 2 == 0) 6.0 else 8.5,
            )
        }
        val cards = LoggedDataEngine.bandCards(edges)
        assertTrue(cards.first { it.signalKey.startsWith("sleep.") }.detail.contains("8.0 across 10 days with 6 to 8 hours of sleep"))
        assertTrue(
            cards.first { it.signalKey.startsWith("activity.") }.detail
                .contains("8.0 across 10 days with 30 to 60 minutes of activity and 2.0 across 10 days with over 60 minutes of activity"),
        )
    }

    @Test
    fun everySentence_passesTheGate_inEnglishAndGerman() {
        var seen = 0
        for (language in InsightLanguage.entries) {
            InsightLanguage.withLanguage(language) {
                for (symptom in SymptomType.entries) {
                    // One history that produces all four cards for this symptom.
                    val days = (-79..0).map { offset ->
                        val i = offset + 79
                        val hours = listOf(5.0, 7.0, 9.0)[i % 3]
                        Fixtures.snapshot(
                            offset = offset,
                            symptoms = listOf(SymptomPoint(symptom, if (hours < 6) 7 else if (i % 2 == 0) 4 else 2)),
                            pain = if (i % 2 == 0) listOf(PainPoint(BodyRegion.LOWER_ABDOMEN_PELVIS, 5)) else emptyList(),
                            activityType = ActivityType.WALKING, activityMinutes = if (i % 2 == 0) 20.0 else 75.0, sleepHours = hours,
                            medicationsTaken = if (offset >= -39) listOf(medication) else emptyList(),
                        )
                    }
                    val raw = LoggedDataEngine.insights(days, today)
                    assertEquals(
                        setOf("medication", "pain", "sleep", "activity"), raw.map { it.signalKey.substringBefore(".") }.toSet(),
                        "$language $symptom",
                    )
                    // The gate keeps every one of them (it would drop a card with a forbidden term).
                    assertEquals(raw.size, HonestyGate.apply(raw, emptySet()).size)
                    for (card in raw) {
                        assertNull(violation(card), "$language: ${card.headline} / ${card.detail}")
                        if (language == InsightLanguage.DE) assertNull(germanViolation(card), "${card.headline} / ${card.detail}")
                        seen += 1
                    }
                    for (card in LoggedDataEngine.resolveNames(raw, emptyMap())) {
                        assertFalse(card.detail.contains(LoggedDataEngine.placeholderOpen) || card.headline.contains(LoggedDataEngine.placeholderOpen))
                    }
                }
            }
        }
        assertTrue(seen >= 2 * SymptomType.entries.size * 4)
    }
}
