// GitHub issue #25 — what the Insights tab can say in the first weeks.
//
// Two parts: the descriptive overview cards (usual level, weekdays, what changed), and the EARLY
// patterns of the correlation engine. The second part is a simulation: how often does an early pattern
// appear when nothing goes with anything, and how much sooner does a real one show.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#25 early patterns and overview cards")
struct EarlyPatternsTests {

    private static let today = Fixtures.day(0)

    private func pain(_ offset: Int, _ severity: Int) -> DaySnapshot {
        Fixtures.snapshot(offset: offset, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
    }

    private func early(_ snapshots: [DaySnapshot]) -> [Insight] {
        EarlyPatternsEngine.insights(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
    }

    // MARK: Usual level

    @Test func baseline_namesTheMiddleAndTheSpread_fromSevenReadings() throws {
        let values = [8, 2, 5, 3, 6, 3, 4]
        let snapshots = values.enumerated().map { pain(-$0.offset, $0.element) }
        let card = try #require(early(snapshots).first { $0.signalKey == "symptom.pelvicPain.baseline" })
        #expect(card.headline == "Pelvic pain: your usual severity is around 4")
        #expect(card.detail == "Across 7 logged days, half of your readings were between 3 and 5; the lowest was 2 and the highest 8.")
        #expect(card.sampleSize == 7 && card.kind == .trend && card.window == .allTime)
        #expect(early(Array(snapshots.prefix(6))).isEmpty, "Six readings are too few to call anything usual.")
    }

    @Test func baseline_isWrittenForTheTwoMostLoggedSymptomsOnly() {
        let snapshots = (0..<10).map { offset in
            Fixtures.snapshot(offset: -offset, symptoms: [
                SymptomPoint(type: .pelvicPain, severity: 5), SymptomPoint(type: .fatigue, severity: 4),
                SymptomPoint(type: .headache, severity: offset < 8 ? 3 : nil),
            ])
        }
        let keys = early(snapshots).map(\.signalKey).filter { $0.hasSuffix(".baseline") }
        #expect(keys == ["symptom.fatigue.baseline", "symptom.pelvicPain.baseline"])
    }

    // MARK: Weekdays

    @Test func weekday_namesHighestAndLowest_whenTheyDifferByAPoint() throws {
        // Fixtures.day(0) is Wednesday 1 January 2025. Three weeks, daily.
        let snapshots = (0..<21).map { back -> DaySnapshot in
            let weekday = Fixtures.calendar.component(.weekday, from: Fixtures.day(-back))   // 1 = Sunday
            return pain(-back, weekday == 3 ? 7 : weekday == 7 ? 2 : 4)                      // Tuesday high, Saturday low
        }
        let card = try #require(early(snapshots).first { $0.signalKey == "symptom.pelvicPain.weekday" })
        #expect(card.headline == "Pelvic pain: highest on Tuesdays, lowest on Saturdays so far")
        #expect(card.detail.hasPrefix("Average severity was 7.0 across 3 Tuesdays and 2.0 across 3 Saturdays."))
        #expect(card.confidence == .low)
    }

    @Test func weekday_saysNothing_onFlatData_orBeforeTwoWeeks() {
        #expect(!early((0..<28).map { pain(-$0, 4) }).contains { $0.signalKey.hasSuffix(".weekday") })
        #expect(!early((0..<13).map { pain(-$0, $0 % 7 == 0 ? 9 : 2) }).contains { $0.signalKey.hasSuffix(".weekday") })
    }

    // MARK: What changed

    @Test func changes_compareTheLastWeek_whenThereIsNoMonthBefore() throws {
        let snapshots = (0..<14).map { pain(-$0, $0 < 7 ? 6 : 3) }
        let card = try #require(early(snapshots).first { $0.signalKey == InsightSignal.changes })
        #expect(card.window == .last7)
        #expect(card.headline == "What changed in the last 7 days")
        #expect(card.detail == "Pelvic pain severity averaged 6.0, up from 3.0.")
    }

    @Test func changes_compareTheLastThirtyDays_onceThereAreSixty() throws {
        let snapshots = (0..<60).map { back in
            Fixtures.snapshot(offset: -back, symptoms: [
                SymptomPoint(type: .pelvicPain, severity: back < 30 ? 3 : 6),
                SymptomPoint(type: .fatigue, severity: 5),
            ])
        }
        let card = try #require(early(snapshots).first { $0.signalKey == InsightSignal.changes })
        #expect(card.window == .last30)
        #expect(card.detail == "Pelvic pain severity averaged 3.0, down from 6.0. The other severities you logged in both periods stayed about the same.")
    }

    @Test func changes_sayWhenNothingMoved_andStaySilentWithoutAPeriodBefore() throws {
        let steady = try #require(early((0..<14).map { pain(-$0, 4) }).first { $0.signalKey == InsightSignal.changes })
        #expect(steady.headline == "The last 7 days looked much like the 7 days before")
        #expect(!early((0..<8).map { pain(-$0, 4) }).contains { $0.signalKey == InsightSignal.changes })
    }

    // MARK: Copy

    /// A logger with several factors and symptoms; `effect` points are added to pelvic pain on caffeine days.
    private func simulated(days: Int, effect: Double, seed: UInt64) -> [DaySnapshot] {
        var rng = Generator(state: seed)
        func severity(_ level: Double, _ sd: Double) -> Int { min(10, max(0, Int((level + sd * rng.normal()).rounded()))) }
        return (0..<days).map { index in
            let caffeine = rng.unit() < 0.5
            var food: [FoodTag] = caffeine ? [.caffeine] : []
            if rng.unit() < 0.4 { food.append(.dairy) }
            if rng.unit() < 0.2 { food.append(.alcohol) }
            if rng.unit() < 0.3 { food.append(.highSugar) }
            var symptoms = [
                SymptomPoint(type: .pelvicPain, severity: severity(4 + (caffeine ? effect : 0), 1.5)),
                SymptomPoint(type: .fatigue, severity: severity(4, 2)),
            ]
            if rng.unit() < 0.4 { symptoms.append(SymptomPoint(type: .headache, severity: severity(4, 1.5))) }
            return Fixtures.snapshot(
                offset: index - days + 1, symptoms: symptoms, foodTags: food,
                activityType: rng.unit() < 0.4 ? .walking : nil,
                sleepQuality: rng.unit() < 0.3 ? .poor : .good,
                stress: Int(rng.unit() * 11), mood: 1 + Int(rng.unit() * 5))
        }
    }

    @Test func everySentence_passesTheGate_inEnglishAndGerman() {
        var seen = 0
        for language in InsightLanguage.allCases {
            InsightLanguage.$override.withValue(language) {
                for seed in 1...40 {
                    let snapshots = simulated(days: 12 + seed, effect: seed % 2 == 0 ? 3 : -3, seed: UInt64(seed) * 31)
                    let cards = EarlyPatternsEngine.insights(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
                        + CorrelationEngine.insights(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
                            .filter { $0.signalKey.hasPrefix("emerging.") }
                    for card in cards {
                        let violation = language == .de
                            ? GermanForbiddenTerms.violation(in: card.headline) ?? GermanForbiddenTerms.violation(in: card.detail)
                            : ForbiddenTerms.violation(in: card.headline) ?? ForbiddenTerms.violation(in: card.detail)
                        #expect(violation == nil, "\(language): '\(violation ?? "")' in: \(card.headline) / \(card.detail)")
                        seen += 1
                    }
                }
            }
        }
        #expect(seen > 100)
    }

    @Test func anEarlyPattern_isWordedAsEarly_atTheLowestConfidence_andIsNoRecommendation() throws {
        // Search the simulated loggers for one with an early pattern.
        for seed in 1...200 {
            let snapshots = simulated(days: 16, effect: 3, seed: UInt64(seed) * 7919)
            let all = InsightsEngine.insights(from: snapshots, asOf: Self.today, dismissed: [], calendar: Fixtures.calendar)
            guard let card = all.first(where: { $0.signalKey.hasPrefix("emerging.") }) else { continue }
            #expect(card.kind == .correlation && card.confidence == .low)
            #expect(card.headline.hasPrefix("Early pattern: "))
            #expect(card.detail.contains("observed days so far") && card.detail.contains("more observed days give a firmer picture"))
            let firmKey = String(card.signalKey.dropFirst("emerging.".count))
            #expect(!all.contains { $0.signalKey == firmKey }, "The same pair is not shown as early AND as a finding.")
            #expect(!all.contains { $0.kind == .recommendation && $0.signalKey.contains(firmKey) })
            return
        }
        Issue.record("No simulated logger produced an early pattern.")
    }

    // MARK: Simulation — chance and real effects

    private struct Generator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
        mutating func normal() -> Double { (0..<12).reduce(0.0) { sum, _ in sum + unit() } - 6 }
    }

    private static let caffeinePain = "food.caffeine"

    /// Shares over `loggers` simulated people after `days` days: any early card, any gated finding, and
    /// (for a real effect) the caffeine and pelvic-pain pair shown either way.
    private func shares(days: Int, effect: Double, loggers: Int = 200) -> (early: Double, firm: Double, pairShown: Double, pairFirm: Double) {
        var early = 0, firm = 0, pairShown = 0, pairFirm = 0
        for logger in 1...loggers {
            let snapshots = simulated(days: days, effect: effect, seed: UInt64(logger) * 104_729 + UInt64(days))
            let cards = CorrelationEngine.insights(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
            let earlyCards = cards.filter { $0.signalKey.hasPrefix("emerging.") }
            let firmCards = cards.filter { !$0.signalKey.hasPrefix("emerging.") }
            if !earlyCards.isEmpty { early += 1 }
            if !firmCards.isEmpty { firm += 1 }
            func isPair(_ card: Insight) -> Bool { card.signalKey.contains(Self.caffeinePain) && card.signalKey.contains("pelvicPain") }
            if cards.contains(where: isPair) { pairShown += 1 }
            if firmCards.contains(where: isPair) { pairFirm += 1 }
        }
        let n = Double(loggers)
        return (Double(early) / n, Double(firm) / n, Double(pairShown) / n, Double(pairFirm) / n)
    }

    @Test(arguments: [14, 21, 30, 45])
    func whenNothingGoesWithAnything_anEarlyPatternIsRare(days: Int) {
        let result = shares(days: days, effect: 0)
        print("EARLY-NULL days=\(days) early=\(result.early) firm=\(result.firm)")
        #expect(result.early <= 0.10, "A chance early pattern should reach one logger in ten at most; got \(result.early).")
    }

    /// Pelvic pain 3 points higher on caffeine days. The share of loggers who see that pair at all
    /// (early or gated) has to reach `atLeast`, and is never below the gated share alone.
    ///
    /// The bars were 0.10 / 0.50 / 0.85 before December 2026. Since then every factor is also tested the
    /// day before and two days before, in the SAME false-discovery family (issue #26: three times the
    /// tests), a day without any food tag no longer counts as "no caffeine" (issue #27: fewer comparison
    /// days), and small samples get the exact test. Fewer chance findings, at the price of a later first
    /// sighting: 0.02 / 0.285 / 0.645. With the corrections for day-to-day dependence and for the weekday
    /// (issue #27, see `DependenceAndWeekdayTests`) measured 0.02 / 0.25 / 0.565.
    @Test(arguments: [(14, 0.01), (21, 0.20), (30, 0.55)])
    func aRealDifference_showsSoonerAsAnEarlyPattern(days: Int, atLeast: Double) {
        let result = shares(days: days, effect: 3)
        print("EARLY-REAL days=\(days) pairShown=\(result.pairShown) pairFirm=\(result.pairFirm)")
        #expect(result.pairShown >= atLeast)
        #expect(result.pairShown >= result.pairFirm)
    }
}
