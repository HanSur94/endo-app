// EndoInsights — regression tests for the review findings in GitHub issues #18–#22.
//
//   #18  a severity finding is worded by the SIGN of the difference ("lower" when it is lower).
//   #19  a symptom never logged on the factor days is not worded "more often".
//   #20  pairs that are true by definition, or read backwards, are never tested.
//   #21  phase windows exist for every recorded cycle, not only the current one.
//   #22  spotting, a skipped day inside a period, bleeding between periods and one odd old cycle do not
//        switch the phases off.
import Testing
import Foundation
@testable import EndoInsights

@Suite("Review regressions — direction-aware copy, excluded pairs, cycle model")
struct DirectionAndCycleRegressionTests {

    private static let cal = Fixtures.calendar
    private static let today = Fixtures.day(0)

    private func correlations(_ snapshots: [DaySnapshot], _ language: InsightLanguage = .en) -> [Insight] {
        InsightLanguage.$override.withValue(language) {
            CorrelationEngine.insights(from: snapshots, asOf: Self.today, calendar: Self.cal)
        }
    }

    // MARK: #18 — severity copy follows the sign.

    @Test func beneficialSeverityFinding_saysLower_notHigher() throws {
        let insight = try #require(correlations(Fixtures.beneficialAssociationFixture())
            .first { $0.signalKey == "correlation.activity.present.symptom.pelvicPain" })
        #expect(insight.headline.hasPrefix("Lower "), "\(insight.headline)")
        #expect(insight.detail.contains("5 points lower"), "\(insight.detail)")
        #expect(!insight.headline.contains("Higher") && !insight.detail.contains("higher"))
    }

    @Test func aggravatingSeverityFinding_stillSaysHigher() throws {
        let insight = try #require(correlations(Fixtures.strongAssociationFixture())
            .first { $0.signalKey == "correlation.food.dairy.symptom.pelvicPain" })
        #expect(insight.headline.hasPrefix("Higher "), "\(insight.headline)")
        #expect(insight.detail.contains("5 points higher"), "\(insight.detail)")
    }

    @Test func beneficialSeverityFinding_german_saysNiedriger() throws {
        let insight = try #require(correlations(Fixtures.beneficialAssociationFixture(), .de)
            .first { $0.signalKey == "correlation.activity.present.symptom.pelvicPain" })
        #expect(insight.headline.contains("niedrigere Stärke"), "\(insight.headline)")
        #expect(insight.detail.contains("5 Punkte niedriger"), "\(insight.detail)")
        #expect(!insight.detail.contains("höher"))
    }

    /// A consistent difference smaller than half a point must not be printed as "~0 points".
    @Test func smallSeverityDifference_neverPrintsZeroPoints() {
        var days: [DaySnapshot] = []
        for i in 0..<20 {   // dairy days: mostly 5, sometimes 6
            days.append(Fixtures.snapshot(
                offset: Fixtures.inTurns(i), symptoms: [SymptomPoint(type: .pelvicPain, severity: i % 5 == 0 ? 6 : 5)],
                foodTags: [.dairy]))
        }
        for i in 20..<40 {  // other days: mostly 5, sometimes 4
            days.append(Fixtures.snapshot(
                offset: Fixtures.inTurns(i), symptoms: [SymptomPoint(type: .pelvicPain, severity: i % 5 == 0 ? 4 : 5)],
                foodTags: [.caffeine]))
        }
        for insight in correlations(days) + correlations(days, .de) {
            #expect(!insight.detail.contains("~0 "), "\(insight.detail)")
            #expect(!insight.detail.contains("etwa 0 "), "\(insight.detail)")
        }
    }

    // MARK: #19 — "never on those days" is not "more often".

    /// Fatigue logged on every caffeine day and on NO dairy day.
    private static func neverOnFactorDaysFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0..<20 { days.append(Fixtures.snapshot(offset: Fixtures.inTurns(i), foodTags: [.dairy])) }
        for i in 20..<40 {
            days.append(Fixtures.snapshot(
                offset: Fixtures.inTurns(i), symptoms: [SymptomPoint(type: .fatigue, severity: nil)], foodTags: [.caffeine]))
        }
        return days
    }

    @Test func symptomNeverLoggedOnFactorDays_saysSo() throws {
        let insight = try #require(correlations(Self.neverOnFactorDaysFixture())
            .first { $0.signalKey == "correlation.food.dairy.symptom.fatigue" })
        #expect(insight.detail.hasPrefix("You did not log fatigue on any of the days you logged"), "\(insight.detail)")
        #expect(!insight.detail.contains("more often"))

        let german = try #require(correlations(Self.neverOnFactorDaysFixture(), .de)
            .first { $0.signalKey == "correlation.food.dairy.symptom.fatigue" })
        #expect(german.detail.contains("an keinem Tag eingetragen"), "\(german.detail)")
        #expect(!german.detail.contains("öfter"))
    }

    /// The mirror image (logged on every caffeine day, never otherwise) has no finite ratio and keeps
    /// the plain "more often".
    @Test func symptomOnlyLoggedOnFactorDays_keepsMoreOften() throws {
        let insight = try #require(correlations(Self.neverOnFactorDaysFixture())
            .first { $0.signalKey == "correlation.food.caffeine.symptom.fatigue" })
        #expect(insight.detail.contains("more often"), "\(insight.detail)")
    }

    @Test func newCopy_passesTheHonestyGate_inBothLanguages() {
        for fixture in [Fixtures.beneficialAssociationFixture(), Self.neverOnFactorDaysFixture()] {
            for language in [InsightLanguage.en, .de] {
                InsightLanguage.$override.withValue(language) {
                    let raw = CorrelationEngine.insights(from: fixture, asOf: Self.today, calendar: Self.cal)
                    let gated = HonestyGate.applyReleaseScan(raw, dismissed: [])
                    #expect(!raw.isEmpty)
                    #expect(gated.count == raw.count, "The gate withheld new copy in \(language).")
                }
            }
        }
    }

    // MARK: #20 — excluded pairs.

    @Test func excludedPairs_areExactlyTheDefinitionalAndBackwardsOnes() {
        for symptom in SymptomType.allCases.map(Optional.some) + [nil] {
            #expect(CorrelationEngine.isExcludedPair(.prnTaken, symptom: symptom))
            #expect(CorrelationEngine.isExcludedPair(.medicationTaken, symptom: symptom))
            #expect(!CorrelationEngine.isExcludedPair(.food(.dairy), symptom: symptom))
            #expect(!CorrelationEngine.isExcludedPair(.sleepPoor, symptom: symptom))
        }
        #expect(CorrelationEngine.isExcludedPair(.moodLow, symptom: .lowMood))
        #expect(!CorrelationEngine.isExcludedPair(.moodLow, symptom: .pelvicPain))
        for phase in CyclePhase.allCases {
            #expect(CorrelationEngine.isExcludedPair(.cyclePhase(phase), symptom: nil))
        }
        #expect(CorrelationEngine.isExcludedPair(.cyclePhase(.menstrual), symptom: .dysmenorrhea))
        #expect(!CorrelationEngine.isExcludedPair(.cyclePhase(.luteal), symptom: .dysmenorrhea))
        #expect(!CorrelationEngine.isExcludedPair(.cyclePhase(.menstrual), symptom: .fatigue))
    }

    /// Pain relief taken on exactly the high-pain days: a perfect same-day association that must not
    /// surface, and must not turn into a discussion prompt either.
    @Test func painReliefOnPainDays_neverSurfaces() {
        var days: [DaySnapshot] = []
        for i in 0..<20 {
            days.append(Fixtures.snapshot(
                offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 8)],
                medicationsTaken: [UUID()], tookPRN: true))
        }
        for i in 20..<40 {
            days.append(Fixtures.snapshot(
                offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 2)], foodTags: [.caffeine]))
        }
        let keys = correlations(days).map(\.signalKey)
            + RecommendationsEngine.recommendations(from: days, asOf: Self.today, calendar: Self.cal).map(\.signalKey)
        #expect(!keys.contains { $0.contains("prn.taken") || $0.contains("medication.taken") }, "\(keys)")
    }

    @Test func lowMoodFactor_againstLowMoodSymptom_neverSurfaces() {
        var days: [DaySnapshot] = []
        for i in 0..<20 {
            days.append(Fixtures.snapshot(offset: -i, symptoms: [SymptomPoint(type: .lowMood, severity: 7)], mood: 1))
        }
        for i in 20..<40 { days.append(Fixtures.snapshot(offset: -i, mood: 4)) }
        #expect(!correlations(days).contains { $0.signalKey.hasPrefix("correlation.mood.low.symptom.lowMood") })
    }

    @Test func cyclePhase_againstBleeding_neverSurfaces() {
        // Every day of five regular cycles is logged, so the phase factors are observed and well sampled.
        var days: [DaySnapshot] = []
        for offset in -112...10 {
            let dayInCycle = ((offset % 28) + 28) % 28
            days.append(Fixtures.snapshot(
                offset: offset, flow: dayInCycle < 4 ? .medium : nil, foodTags: [.caffeine]))
        }
        let keys = correlations(days).map(\.signalKey)
        #expect(!keys.contains { $0.hasPrefix("correlation.cyclePhase.") && $0.hasSuffix(".bleeding") }, "\(keys)")
    }

    // MARK: #21 — every recorded cycle has phase windows.

    private func phase(_ offset: Int, in snapshots: [DaySnapshot]) -> CyclePhase? {
        guard let model = CyclePhaseMapper.cycleModel(from: snapshots, calendar: Self.cal) else { return nil }
        return CyclePhaseMapper.phase(for: Fixtures.day(offset), in: model.windows, calendar: Self.cal)
    }

    /// Period starts every 28 days, three days of flow each.
    private static func periods(starts: [Int], length: Int = 3, flow: FlowIntensity = .medium) -> [DaySnapshot] {
        starts.flatMap { start in (0..<length).map { Fixtures.snapshot(offset: start + $0, flow: flow) } }
    }

    @Test func daysInEarlierCycles_getAPhase() {
        let days = Self.periods(starts: [-84, -56, -28, 0])
        // First recorded cycle: starts at -84, the next start is -56 → ovulation centre -70, band 2.
        #expect(phase(-84, in: days) == .menstrual)
        #expect(phase(-78, in: days) == .follicular)
        #expect(phase(-70, in: days) == .ovulatory)
        #expect(phase(-60, in: days) == .luteal)
        #expect(phase(-57, in: days) == .luteal)
        #expect(phase(-56, in: days) == .menstrual)          // the next cycle takes over on its start day
        // The current cycle is still estimated from the median, as before.
        #expect(phase(14, in: days) == .ovulatory)
        #expect(phase(27, in: days) == .luteal)
        #expect(phase(28, in: days) == nil)                  // past the predicted next start
    }

    /// A completed cycle uses its ACTUAL length: 26 days here, so ovulation sits 14 days before the
    /// next recorded start, not where the median would put it.
    @Test func completedCycle_usesItsActualLength() {
        let days = Self.periods(starts: [-82, -54, -26, 0])   // gaps 28, 28, 26 → spread 2, band 2
        #expect(phase(-12, in: days) == .ovulatory)          // -26 + 26 - 14
        #expect(phase(-9, in: days) == .luteal)
    }

    @Test func symptomsInEarlierCycles_countTowardPhaseInsights() throws {
        var days = Self.periods(starts: [-84, -56, -28, 0])
        // Pelvic pain in the luteal window of each of the three COMPLETED cycles, none in the current one.
        for start in [-84, -56, -28] {
            for d in 20...22 {
                days.append(Fixtures.snapshot(offset: start + d, symptoms: [SymptomPoint(type: .pelvicPain, severity: 6)]))
            }
        }
        let insights = CyclePhaseMapper.insights(from: days, asOf: Self.today, calendar: Self.cal)
        let luteal = try #require(insights.first { $0.signalKey == "cyclePhase.luteal.symptom.pelvicPain" })
        #expect(luteal.sampleSize == 9)
    }

    /// A cycle far from the usual length (most often a period that was never logged) stays unlabelled,
    /// while the cycles around it keep their phases.
    @Test func implausiblyLongCycle_isLeftUnlabelled() {
        let days = Self.periods(starts: [-168, -140, -112, -56, -28, 0])   // one 56-day gap
        #expect(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal) == nil,
                "Within the six most recent cycles a 56-day gap is still irregular.")
        // Push the long gap out of the recent window: it no longer disables phases, but stays unlabelled.
        let longer = Self.periods(starts: [-280, -224, -196, -168, -140, -112, -84, -56, -28, 0])
        #expect(phase(-250, in: longer) == nil)
        #expect(phase(-210, in: longer) == .ovulatory)       // -224 + 28 - 14
    }

    // MARK: #22 — robust period detection.

    @Test func spottingBetweenPeriods_doesNotStartACycle() {
        var days = Self.periods(starts: [-84, -56, -28, 0])
        days.append(Fixtures.snapshot(offset: -42, flow: .spotting))   // mid-cycle spotting
        days.append(Fixtures.snapshot(offset: -14, flow: .spotting))
        #expect(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal) != nil)
        #expect(phase(-42, in: days) == .ovulatory, "The spotting day is an ordinary cycle day.")
    }

    @Test func spottingBeforeFlow_doesNotMoveThePeriodStart() {
        var days = Self.periods(starts: [-84, -56, -28, 0])
        days.append(Fixtures.snapshot(offset: -30, flow: .spotting))
        days.append(Fixtures.snapshot(offset: -29, flow: .spotting))
        let flowDays = days.filter { $0.flow != .spotting }.map(\.day)
        let spotting = days.filter { $0.flow == .spotting }.map(\.day)
        let starts = CyclePhaseMapper.periods(flowDays: flowDays, spottingDays: spotting, calendar: Self.cal)
            .compactMap(\.first)
        #expect(starts == [-84, -56, -28, 0].map(Fixtures.day))
    }

    @Test func spottingOnly_isNeverAPeriod() {
        let days = Self.periods(starts: [-84, -56, -28, 0], flow: .spotting)
        #expect(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal) == nil)
    }

    @Test func skippedDayInsideAPeriod_doesNotSplitIt() {
        // Each period: flow on days 0, 1 and 3 (day 2 not logged); the last one skips two days.
        var days: [DaySnapshot] = []
        for start in [-84, -56, -28] {
            for d in [0, 1, 3] { days.append(Fixtures.snapshot(offset: start + d, flow: .medium)) }
        }
        for d in [0, 3] { days.append(Fixtures.snapshot(offset: d, flow: .light)) }
        let runs = CyclePhaseMapper.periods(flowDays: days.map(\.day), spottingDays: [], calendar: Self.cal)
        #expect(runs.count == 4)
        #expect(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal)?.confidence == .medium)
        #expect(phase(-82, in: days) == .menstrual, "The unlogged day inside the period is still menstrual.")
    }

    @Test func bleedingSoonAfterAPeriodStart_isNotANewCycle() {
        var days = Self.periods(starts: [-84, -56, -28, 0])
        days.append(Fixtures.snapshot(offset: -46, flow: .light))   // 10 days after the -56 start
        let runs = CyclePhaseMapper.periods(flowDays: days.map(\.day), spottingDays: [], calendar: Self.cal)
        #expect(runs.compactMap(\.first) == [-84, -56, -28, 0].map(Fixtures.day))
        #expect(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal)?.confidence == .medium)
    }

    @Test func oneOddCycleLongAgo_doesNotDisablePhases() {
        // Oldest gap is 45 days; the six most recent are all 28.
        let days = Self.periods(starts: [-213, -168, -140, -112, -84, -56, -28, 0])
        let model = CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal)
        #expect(model?.confidence == .medium)
    }

    @Test func aStreamSuppressedThroughout_stillHasNoModel() {
        let days = Self.periods(starts: [-84, -56, -28, 0]).map { snap in
            Fixtures.snapshot(offset: Self.cal.dateComponents([.day], from: Fixtures.day(0), to: snap.day).day!,
                              flow: snap.flow, suppressed: true)
        }
        #expect(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal) == nil)
    }

    /// Issue #28: suppression that begins after natural cycles ends the cycle estimate from then on,
    /// and leaves the phases of the natural cycles before it in place.
    @Test func suppressionBeginningLater_keepsEarlierPhases_andStopsTheCurrentEstimate() throws {
        var days = Self.periods(starts: [-84, -56, -28, 0])
        days.append(Fixtures.snapshot(offset: 5, suppressed: true))
        let model = try #require(CyclePhaseMapper.cycleModel(from: days, calendar: Self.cal))
        #expect(CyclePhaseMapper.phase(for: Fixtures.day(-40), in: model.windows, calendar: Self.cal) != nil)
        // Nothing on or after the last period start: the current cycle is not estimated while suppressed.
        for offset in 0...30 {
            #expect(CyclePhaseMapper.phase(for: Fixtures.day(offset), in: model.windows, calendar: Self.cal) == nil,
                    "day \(offset) must lie in no estimated phase")
        }
    }
}
