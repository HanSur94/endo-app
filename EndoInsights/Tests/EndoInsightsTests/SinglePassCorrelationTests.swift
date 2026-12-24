// EndoInsights — GitHub issue #29: the correlation pipeline runs once per recompute, and each pair
// costs one rank-based pass. These tests prove the results did not change:
//   • the rank pass against the former O(m·n) pair scans (kept here as the reference), bit for bit;
//   • the composed engine against every engine run on its own (each recomputing the findings);
//   • and, outside this file, the shared golden vectors, which were written by the engine BEFORE this
//     change and still pass unchanged after it.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#29 correlations computed once, one rank pass per pair")
struct SinglePassCorrelationTests {

    // MARK: - The former pair scans, verbatim, as the reference.

    static func pairScanDelta(_ W: [Double], _ O: [Double]) -> Double? {
        guard !W.isEmpty, !O.isEmpty else { return nil }
        var greater = 0, less = 0
        for w in W { for o in O { if w > o { greater += 1 } else if w < o { less += 1 } } }
        return Double(greater - less) / Double(W.count * O.count)
    }

    static func pairScanP(_ W: [Double], _ O: [Double]) -> Double {
        let m = W.count, n = O.count
        guard m > 0, n > 0 else { return 1.0 }
        var greater = 0, ties = 0
        for w in W { for o in O { if w > o { greater += 1 } else if w == o { ties += 1 } } }
        let U = Double(greater) + 0.5 * Double(ties)
        let muU = Double(m * n) / 2.0
        let pooled = (W + O).sorted()
        var tieSum = 0.0
        var i = 0
        while i < pooled.count {
            var j = i + 1
            while j < pooled.count, pooled[j] == pooled[i] { j += 1 }
            let t = Double(j - i)
            tieSum += t * t * t - t
            i = j
        }
        let total = Double(m + n)
        let tieTerm = total > 1 ? tieSum / (total * (total - 1)) : 0.0
        let varianceU = (Double(m * n) / 12.0) * ((total + 1) - tieTerm)
        guard varianceU > 0 else { return 1.0 }
        let z = (U - muU) / varianceU.squareRoot()
        return 2 * (1 - CorrelationStats.normalCDF(abs(z)))
    }

    @Test func rankPass_equalsThePairScans_bitForBit() {
        var rng = GoldenScenarios.Generator(state: 29)
        for round in 0..<400 {
            let m = rng.int(1, 40), n = rng.int(1, 40)
            // Whole-number severities (heavy ties) in most rounds, half steps and a wide range in the rest.
            let wide = round % 5 == 4
            func value() -> Double { wide ? Double(rng.int(-200, 200)) / 2.0 : Double(rng.int(0, 10)) }
            let W = (0..<m).map { _ in value() }
            let O = (0..<n).map { _ in value() }
            #expect(CorrelationStats.cliffsDelta(present: W, absent: O) == Self.pairScanDelta(W, O))
            #expect(CorrelationStats.mannWhitneyP(present: W, absent: O) == Self.pairScanP(W, O))
            let ranks = CorrelationStats.rankSummary(present: W, absent: O)!
            #expect(ranks.cliffsDelta == Self.pairScanDelta(W, O))
            #expect(CorrelationStats.mannWhitneyP(ranks) == Self.pairScanP(W, O))
        }
    }

    @Test func rankPass_emptyGroup_isNil_andAllTied_isPOne() {
        #expect(CorrelationStats.rankSummary(present: [], absent: [1, 2]) == nil)
        #expect(CorrelationStats.rankSummary(present: [1], absent: []) == nil)
        #expect(CorrelationStats.mannWhitneyP(present: [3, 3, 3], absent: [3, 3]) == 1.0)
        #expect(CorrelationStats.cliffsDelta(present: [3, 3, 3], absent: [3, 3]) == 0)
    }

    // MARK: - One run, same output.

    @Test func analysis_carriesTheSameInsightsAndFindingsAsTheSeparateEntryPoints() {
        for scenario in GoldenScenarios.all {
            let cal = GoldenCodec.calendar
            let analysis = CorrelationEngine.analyze(from: scenario.days, asOf: scenario.today, calendar: cal)
            #expect(analysis.insights == CorrelationEngine.insights(from: scenario.days, asOf: scenario.today, calendar: cal))
            #expect(analysis.findings == CorrelationEngine.scoredCandidates(from: scenario.days, asOf: scenario.today, calendar: cal))
            // One finding per shown card that is not an early pattern, in the same order.
            #expect(analysis.findings.map(\.signalKey)
                == analysis.insights.map(\.signalKey).filter { !$0.hasPrefix("emerging.") })
        }
    }

    /// The composed engine, which computes the findings once, returns exactly what the engines return
    /// when each of them is called on its own and computes the findings itself.
    @Test func composedEngine_equalsEveryEngineRunOnItsOwn() {
        var sawRecommendation = false, sawFlare = false
        for scenario in GoldenScenarios.all {
            let cal = GoldenCodec.calendar
            let days = scenario.days, today = scenario.today
            // The periods of the scenario when it has any; else each engine reads the per-day flags itself.
            let sup = scenario.suppression.map { periods in
                Suppression(periods: periods.map { SuppressionPeriod(start: $0.start, end: $0.end) }, calendar: cal)
            }
            let separately = LoggedDataEngine.resolveMedicationNames(in: HonestyGate.apply(
                EarlyPatternsEngine.insights(from: days, asOf: today, calendar: cal)
                    + TrendsEngine.trends(from: days, asOf: today, calendar: cal, suppression: sup)
                    + LoggedDataEngine.insights(from: days, asOf: today, calendar: cal, suppression: sup)
                    + CyclePhaseMapper.insights(from: days, asOf: today, calendar: cal, suppression: sup)
                    + CorrelationEngine.insights(from: days, asOf: today, calendar: cal, suppression: sup)
                    + RecommendationsEngine.recommendations(from: days, asOf: today, calendar: cal, suppression: sup)
                    + FlareEngine.flareWarning(from: days, asOf: today, calendar: cal, suppression: sup),
                dismissed: []), names: scenario.medicationNames)
            let composed = GoldenRunner.insights(for: scenario)
            #expect(composed == separately, "\(scenario.name)")
            sawRecommendation = sawRecommendation || composed.contains { $0.kind == .recommendation }
            sawFlare = sawFlare || composed.contains { $0.kind == .flare && !$0.isInsufficiencyNotice }
        }
        // The comparison is only worth something if the scenarios reach both downstream engines.
        #expect(sawRecommendation)
        #expect(sawFlare)
    }

    @Test func dayTable_readsOneValuePerDay_theMaxSeverity() {
        let days = [
            Fixtures.snapshot(offset: 0, symptoms: [SymptomPoint(type: .fatigue, severity: 3), SymptomPoint(type: .fatigue, severity: 7)], flow: .light),
            Fixtures.snapshot(offset: 1, symptoms: [SymptomPoint(type: .fatigue, severity: nil)]),
            Fixtures.snapshot(offset: 2, stress: 4),
        ]
        let table = CorrelationEngine.DayTable(days)
        #expect(table.severity[.fatigue] == [7, nil, nil])
        #expect(table.logged[.fatigue] == [true, true, false])
        #expect(table.severity[.headache] == nil)
        #expect(table.bleeding == [true, false, false])
    }
}
