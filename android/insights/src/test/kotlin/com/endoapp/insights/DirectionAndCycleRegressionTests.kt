// EndoInsights (:insights) — regression tests for the review findings in GitHub issues #18–#22.
//
// The Kotlin mirror of `EndoInsights/Tests/EndoInsightsTests/DirectionAndCycleRegressionTests.swift`,
// German cases included.
//
//   #18  a severity finding is worded by the SIGN of the difference ("lower" when it is lower).
//   #19  a symptom never logged on the factor days is not worded "more often".
//   #20  pairs that are true by definition, or read backwards, are never tested.
//   #21  phase windows exist for every recorded cycle, not only the current one.
//   #22  spotting, a skipped day inside a period, bleeding between periods and one odd old cycle do not
//        switch the phases off.
package com.endoapp.insights

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.util.UUID

class DirectionAndCycleRegressionTests {

    private val today = Fixtures.day(0)

    private fun correlations(snapshots: List<DaySnapshot>, language: InsightLanguage = InsightLanguage.EN): List<Insight> =
        InsightLanguage.withLanguage(language) { CorrelationEngine.insights(from = snapshots, asOf = today) }

    // MARK: #18 — severity copy follows the sign.

    @Test
    fun beneficialSeverityFinding_saysLower_notHigher() {
        val insight = correlations(Fixtures.beneficialAssociationFixture())
            .first { it.signalKey == "correlation.activity.present.symptom.pelvicPain" }
        assertTrue(insight.headline.startsWith("Lower "), insight.headline)
        assertTrue(insight.detail.contains("5 points lower"), insight.detail)
        assertFalse(insight.headline.contains("Higher") || insight.detail.contains("higher"))
    }

    @Test
    fun beneficialSeverityFinding_german_saysNiedriger() {
        val insight = correlations(Fixtures.beneficialAssociationFixture(), InsightLanguage.DE)
            .first { it.signalKey == "correlation.activity.present.symptom.pelvicPain" }
        assertTrue(insight.headline.contains("niedrigere Stärke"), insight.headline)
        assertTrue(insight.detail.contains("5 Punkte niedriger"), insight.detail)
        assertFalse(insight.detail.contains("höher"))
    }

    @Test
    fun aggravatingSeverityFinding_stillSaysHigher() {
        val insight = correlations(Fixtures.strongAssociationFixture())
            .first { it.signalKey == "correlation.food.dairy.symptom.pelvicPain" }
        assertTrue(insight.headline.startsWith("Higher "), insight.headline)
        assertTrue(insight.detail.contains("5 points higher"), insight.detail)
    }

    /** A consistent difference smaller than half a point must not be printed as "~0 points". */
    @Test
    fun smallSeverityDifference_neverPrintsZeroPoints() {
        val days = mutableListOf<DaySnapshot>()
        for (i in 0 until 20) { // dairy days: mostly 5, sometimes 6
            days += Fixtures.snapshot(
                offset = Fixtures.inTurns(i),
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i % 5 == 0) 6 else 5)),
                foodTags = listOf(FoodTag.DAIRY),
            )
        }
        for (i in 20 until 40) { // other days: mostly 5, sometimes 4
            days += Fixtures.snapshot(
                offset = Fixtures.inTurns(i),
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, if (i % 5 == 0) 4 else 5)),
                foodTags = listOf(FoodTag.CAFFEINE),
            )
        }
        for (insight in correlations(days) + correlations(days, InsightLanguage.DE)) {
            assertFalse(insight.detail.contains("~0 "), insight.detail)
            assertFalse(insight.detail.contains("etwa 0 "), insight.detail)
        }
    }

    // MARK: #19 — "never on those days" is not "more often".

    /** Fatigue logged on every caffeine day and on NO dairy day. */
    private fun neverOnFactorDaysFixture(): List<DaySnapshot> {
        val days = mutableListOf<DaySnapshot>()
        for (i in 0 until 20) days += Fixtures.snapshot(offset = Fixtures.inTurns(i), foodTags = listOf(FoodTag.DAIRY))
        for (i in 20 until 40) {
            days += Fixtures.snapshot(
                offset = Fixtures.inTurns(i),
                symptoms = listOf(SymptomPoint(SymptomType.FATIGUE, null)),
                foodTags = listOf(FoodTag.CAFFEINE),
            )
        }
        return days
    }

    @Test
    fun symptomNeverLoggedOnFactorDays_saysSo() {
        val insight = correlations(neverOnFactorDaysFixture())
            .first { it.signalKey == "correlation.food.dairy.symptom.fatigue" }
        assertTrue(insight.detail.startsWith("You did not log fatigue on any of the days you logged"), insight.detail)
        assertFalse(insight.detail.contains("more often"))

        val german = correlations(neverOnFactorDaysFixture(), InsightLanguage.DE)
            .first { it.signalKey == "correlation.food.dairy.symptom.fatigue" }
        assertTrue(german.detail.contains("an keinem Tag eingetragen"), german.detail)
        assertFalse(german.detail.contains("öfter"))
    }

    /** The mirror image has no finite ratio and keeps the plain "more often". */
    @Test
    fun symptomOnlyLoggedOnFactorDays_keepsMoreOften() {
        val insight = correlations(neverOnFactorDaysFixture())
            .first { it.signalKey == "correlation.food.caffeine.symptom.fatigue" }
        assertTrue(insight.detail.contains("more often"), insight.detail)
    }

    @Test
    fun newCopy_passesTheHonestyGate_inBothLanguages() {
        for (fixture in listOf(Fixtures.beneficialAssociationFixture(), neverOnFactorDaysFixture())) {
            for (language in InsightLanguage.entries) {
                InsightLanguage.withLanguage(language) {
                    val raw = CorrelationEngine.insights(from = fixture, asOf = today)
                    val gated = HonestyGate.applyReleaseScan(raw, dismissed = emptySet())
                    assertTrue(raw.isNotEmpty())
                    assertEquals(raw.size, gated.size, "The gate withheld new copy in $language.")
                }
            }
        }
    }

    // MARK: #20 — excluded pairs.

    @Test
    fun excludedPairs_areExactlyTheDefinitionalAndBackwardsOnes() {
        val targets: List<SymptomType?> = SymptomType.entries + listOf(null)
        for (symptom in targets) {
            assertTrue(CorrelationEngine.isExcludedPair(Factor.PrnTaken, symptom))
            assertTrue(CorrelationEngine.isExcludedPair(Factor.MedicationTaken, symptom))
            assertFalse(CorrelationEngine.isExcludedPair(Factor.Food(FoodTag.DAIRY), symptom))
            assertFalse(CorrelationEngine.isExcludedPair(Factor.SleepPoor, symptom))
        }
        assertTrue(CorrelationEngine.isExcludedPair(Factor.MoodLow, SymptomType.LOW_MOOD))
        assertFalse(CorrelationEngine.isExcludedPair(Factor.MoodLow, SymptomType.PELVIC_PAIN))
        for (phase in CyclePhase.entries) {
            assertTrue(CorrelationEngine.isExcludedPair(Factor.CyclePhaseFactor(phase), null))
        }
        assertTrue(CorrelationEngine.isExcludedPair(Factor.CyclePhaseFactor(CyclePhase.MENSTRUAL), SymptomType.DYSMENORRHEA))
        assertFalse(CorrelationEngine.isExcludedPair(Factor.CyclePhaseFactor(CyclePhase.LUTEAL), SymptomType.DYSMENORRHEA))
        assertFalse(CorrelationEngine.isExcludedPair(Factor.CyclePhaseFactor(CyclePhase.MENSTRUAL), SymptomType.FATIGUE))
    }

    /** Pain relief taken on exactly the high-pain days must not surface, nor become a discussion prompt. */
    @Test
    fun painReliefOnPainDays_neverSurfaces() {
        val days = mutableListOf<DaySnapshot>()
        for (i in 0 until 20) {
            days += Fixtures.snapshot(
                offset = -i,
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, 8)),
                medicationsTaken = listOf(UUID.randomUUID()),
                tookPRN = true,
            )
        }
        for (i in 20 until 40) {
            days += Fixtures.snapshot(
                offset = -i,
                symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, 2)),
                foodTags = listOf(FoodTag.CAFFEINE),
            )
        }
        val keys = correlations(days).map { it.signalKey } +
            RecommendationsEngine.recommendations(from = days, asOf = today).map { it.signalKey }
        assertFalse(keys.any { it.contains("prn.taken") || it.contains("medication.taken") }, keys.toString())
    }

    @Test
    fun lowMoodFactor_againstLowMoodSymptom_neverSurfaces() {
        val days = mutableListOf<DaySnapshot>()
        for (i in 0 until 20) {
            days += Fixtures.snapshot(offset = -i, symptoms = listOf(SymptomPoint(SymptomType.LOW_MOOD, 7)), mood = 1)
        }
        for (i in 20 until 40) days += Fixtures.snapshot(offset = -i, mood = 4)
        assertFalse(correlations(days).any { it.signalKey.startsWith("correlation.mood.low.symptom.lowMood") })
    }

    @Test
    fun cyclePhase_againstBleeding_neverSurfaces() {
        // Every day of five regular cycles is logged, so the phase factors are observed and well sampled.
        val days = (-112..10).map { offset ->
            val dayInCycle = ((offset % 28) + 28) % 28
            Fixtures.snapshot(
                offset = offset,
                flow = if (dayInCycle < 4) FlowIntensity.MEDIUM else null,
                foodTags = listOf(FoodTag.CAFFEINE),
            )
        }
        val keys = correlations(days).map { it.signalKey }
        assertFalse(keys.any { it.startsWith("correlation.cyclePhase.") && it.endsWith(".bleeding") }, keys.toString())
    }

    // MARK: #21 — every recorded cycle has phase windows.

    private fun phase(offset: Int, snapshots: List<DaySnapshot>): CyclePhase? {
        val model = CyclePhaseMapper.cycleModel(snapshots) ?: return null
        return CyclePhaseMapper.phase(Fixtures.day(offset), model.windows)
    }

    private fun periods(starts: List<Int>, length: Int = 3, flow: FlowIntensity = FlowIntensity.MEDIUM): List<DaySnapshot> =
        starts.flatMap { start -> (0 until length).map { Fixtures.snapshot(offset = start + it, flow = flow) } }

    @Test
    fun daysInEarlierCycles_getAPhase() {
        val days = periods(listOf(-84, -56, -28, 0))
        // First recorded cycle: starts at -84, the next start is -56 → ovulation centre -70, band 2.
        assertEquals(CyclePhase.MENSTRUAL, phase(-84, days))
        assertEquals(CyclePhase.FOLLICULAR, phase(-78, days))
        assertEquals(CyclePhase.OVULATORY, phase(-70, days))
        assertEquals(CyclePhase.LUTEAL, phase(-60, days))
        assertEquals(CyclePhase.LUTEAL, phase(-57, days))
        assertEquals(CyclePhase.MENSTRUAL, phase(-56, days)) // the next cycle takes over on its start day
        // The current cycle is still estimated from the median, as before.
        assertEquals(CyclePhase.OVULATORY, phase(14, days))
        assertEquals(CyclePhase.LUTEAL, phase(27, days))
        assertNull(phase(28, days)) // past the predicted next start
    }

    /** A completed cycle uses its ACTUAL length: 26 days here. */
    @Test
    fun completedCycle_usesItsActualLength() {
        val days = periods(listOf(-82, -54, -26, 0)) // gaps 28, 28, 26 → spread 2, band 2
        assertEquals(CyclePhase.OVULATORY, phase(-12, days)) // -26 + 26 - 14
        assertEquals(CyclePhase.LUTEAL, phase(-9, days))
    }

    @Test
    fun symptomsInEarlierCycles_countTowardPhaseInsights() {
        val days = periods(listOf(-84, -56, -28, 0)).toMutableList()
        // Pelvic pain in the luteal window of each of the three COMPLETED cycles, none in the current one.
        for (start in listOf(-84, -56, -28)) {
            for (d in 20..22) {
                days += Fixtures.snapshot(offset = start + d, symptoms = listOf(SymptomPoint(SymptomType.PELVIC_PAIN, 6)))
            }
        }
        val luteal = CyclePhaseMapper.insights(from = days, asOf = today)
            .first { it.signalKey == "cyclePhase.luteal.symptom.pelvicPain" }
        assertEquals(9, luteal.sampleSize)
    }

    /** A cycle far from the usual length stays unlabelled, while the cycles around it keep their phases. */
    @Test
    fun implausiblyLongCycle_isLeftUnlabelled() {
        val days = periods(listOf(-168, -140, -112, -56, -28, 0)) // one 56-day gap
        assertNull(CyclePhaseMapper.cycleModel(days), "Within the six most recent cycles a 56-day gap is still irregular.")
        // Push the long gap out of the recent window: it no longer disables phases, but stays unlabelled.
        val longer = periods(listOf(-280, -224, -196, -168, -140, -112, -84, -56, -28, 0))
        assertNull(phase(-250, longer))
        assertEquals(CyclePhase.OVULATORY, phase(-210, longer)) // -224 + 28 - 14
    }

    // MARK: #22 — robust period detection.

    private val regularStarts = listOf(-84, -56, -28, 0)

    @Test
    fun spottingBetweenPeriods_doesNotStartACycle() {
        val days = periods(regularStarts) +
            Fixtures.snapshot(offset = -42, flow = FlowIntensity.SPOTTING) + // mid-cycle spotting
            Fixtures.snapshot(offset = -14, flow = FlowIntensity.SPOTTING)
        assertNotNull(CyclePhaseMapper.cycleModel(days))
        assertEquals(CyclePhase.OVULATORY, phase(-42, days), "The spotting day is an ordinary cycle day.")
    }

    @Test
    fun spottingBeforeFlow_doesNotMoveThePeriodStart() {
        val days = periods(regularStarts) +
            Fixtures.snapshot(offset = -30, flow = FlowIntensity.SPOTTING) +
            Fixtures.snapshot(offset = -29, flow = FlowIntensity.SPOTTING)
        val flowDays = days.filter { it.flow != FlowIntensity.SPOTTING }.map { it.day }
        val spotting = days.filter { it.flow == FlowIntensity.SPOTTING }.map { it.day }
        val starts = CyclePhaseMapper.periods(flowDays = flowDays, spottingDays = spotting).mapNotNull { it.firstOrNull() }
        assertEquals(regularStarts.map { Fixtures.day(it) }, starts)
    }

    @Test
    fun spottingOnly_isNeverAPeriod() {
        assertNull(CyclePhaseMapper.cycleModel(periods(regularStarts, flow = FlowIntensity.SPOTTING)))
    }

    @Test
    fun skippedDayInsideAPeriod_doesNotSplitIt() {
        // Each period: flow on days 0, 1 and 3 (day 2 not logged); the last one skips two days.
        val days = mutableListOf<DaySnapshot>()
        for (start in listOf(-84, -56, -28)) {
            for (d in listOf(0, 1, 3)) days += Fixtures.snapshot(offset = start + d, flow = FlowIntensity.MEDIUM)
        }
        for (d in listOf(0, 3)) days += Fixtures.snapshot(offset = d, flow = FlowIntensity.LIGHT)
        assertEquals(4, CyclePhaseMapper.periods(flowDays = days.map { it.day }, spottingDays = emptyList()).size)
        assertEquals(InsightConfidence.MEDIUM, CyclePhaseMapper.cycleModel(days)?.confidence)
        assertEquals(CyclePhase.MENSTRUAL, phase(-82, days), "The unlogged day inside the period is still menstrual.")
    }

    @Test
    fun bleedingSoonAfterAPeriodStart_isNotANewCycle() {
        val days = periods(regularStarts) + Fixtures.snapshot(offset = -46, flow = FlowIntensity.LIGHT) // 10 days after -56
        val starts = CyclePhaseMapper.periods(flowDays = days.map { it.day }, spottingDays = emptyList())
            .mapNotNull { it.firstOrNull() }
        assertEquals(regularStarts.map { Fixtures.day(it) }, starts)
        assertEquals(InsightConfidence.MEDIUM, CyclePhaseMapper.cycleModel(days)?.confidence)
    }

    @Test
    fun oneOddCycleLongAgo_doesNotDisablePhases() {
        // Oldest gap is 45 days; the six most recent are all 28.
        val days = periods(listOf(-213, -168, -140, -112, -84, -56, -28, 0))
        assertEquals(InsightConfidence.MEDIUM, CyclePhaseMapper.cycleModel(days)?.confidence)
    }

    @Test
    fun aStreamSuppressedThroughout_stillHasNoModel() {
        val days = regularStarts.flatMap { start ->
            (0 until 3).map { Fixtures.snapshot(offset = start + it, flow = FlowIntensity.MEDIUM, suppressed = true) }
        }
        assertNull(CyclePhaseMapper.cycleModel(days))
    }

    /** Issue #28: suppression that begins after natural cycles ends the cycle estimate from then on, and
     *  leaves the phases of the natural cycles before it in place. */
    @Test
    fun suppressionBeginningLater_keepsEarlierPhases_andStopsTheCurrentEstimate() {
        val days = periods(regularStarts) + Fixtures.snapshot(offset = 5, suppressed = true)
        val model = CyclePhaseMapper.cycleModel(days)
        assertNotNull(model)
        assertNotNull(CyclePhaseMapper.phase(Fixtures.day(-40), model!!.windows))
        for (offset in 0..30) assertNull(CyclePhaseMapper.phase(Fixtures.day(offset), model.windows), "day $offset")
    }
}
