// EndoInsights — tests for the December 2026 engine changes (GitHub issues #26, #27, #28, #30).
//
// Mirrored in Kotlin by `android/insights/src/test/kotlin/com/endoapp/insights/EngineHonestyDecember2026Tests.kt`
// (same fixtures, same expectations; the German checks exist on this side only).
import Foundation
import Testing
@testable import EndoInsights

// MARK: - Shared helpers

private enum Days {
    static let cal = Fixtures.calendar
    static let today = Fixtures.day(0)

    /// A copy of a snapshot with another `suppressed` flag.
    static func flagged(_ snap: DaySnapshot, suppressed: Bool) -> DaySnapshot {
        DaySnapshot(
            day: snap.day, symptoms: snap.symptoms, pain: snap.pain, flow: snap.flow, clots: snap.clots,
            foodTags: snap.foodTags, activityType: snap.activityType, activityMinutes: snap.activityMinutes,
            activityIntensity: snap.activityIntensity, sleepHours: snap.sleepHours, sleepQuality: snap.sleepQuality,
            medicationsTaken: snap.medicationsTaken, tookPRN: snap.tookPRN, stress: snap.stress, mood: snap.mood,
            hasNote: snap.hasNote, suppressed: suppressed)
    }

    /// No forbidden term in either field, in the given language.
    static func violation(_ insight: Insight, _ language: InsightLanguage) -> String? {
        language == .de
            ? GermanForbiddenTerms.violation(in: insight.headline) ?? GermanForbiddenTerms.violation(in: insight.detail)
            : ForbiddenTerms.violation(in: insight.headline) ?? ForbiddenTerms.violation(in: insight.detail)
    }

    /// Regular 28-day cycles with a 3-day period, from `first` for `cycles` cycles: the offsets of the period days.
    static func periodOffsets(first: Int, cycles: Int) -> Set<Int> {
        var out: Set<Int> = []
        for cycle in 0..<cycles { for d in 0..<3 { out.insert(first + cycle * 28 + d) } }
        return out
    }
}

// MARK: - #28 suppression as periods

@Suite("#28 suppression per period")
struct SuppressionPeriodTests {

    @Test func periods_fromModeChanges() {
        let periods = SuppressionPeriod.periods(fromChanges: [
            (date: Fixtures.day(30), suppressed: true),
            (date: Fixtures.day(0), suppressed: false),
            (date: Fixtures.day(10), suppressed: true),
            (date: Fixtures.day(20), suppressed: false),
        ], calendar: Days.cal)
        #expect(periods == [
            SuppressionPeriod(start: Fixtures.day(10), end: Fixtures.day(19)),
            SuppressionPeriod(start: Fixtures.day(30), end: nil),
        ])
        #expect(SuppressionPeriod.periods(fromChanges: [], calendar: Days.cal).isEmpty)
        #expect(SuppressionPeriod.periods(fromChanges: [(date: Fixtures.day(3), suppressed: false)], calendar: Days.cal).isEmpty)
    }

    @Test func periods_mergeAndAnswerDayQuestions() {
        let suppression = Suppression(periods: [
            SuppressionPeriod(start: Fixtures.day(10), end: Fixtures.day(15)),
            SuppressionPeriod(start: Fixtures.day(16), end: Fixtures.day(20)),   // touches the first
            SuppressionPeriod(start: Fixtures.day(50), end: Fixtures.day(40)),   // inverted: dropped
            SuppressionPeriod(start: Fixtures.day(60), end: nil),
        ], calendar: Days.cal)
        #expect(suppression.ranges.count == 2)
        #expect(suppression.contains(Fixtures.day(10), calendar: Days.cal))
        #expect(suppression.contains(Fixtures.day(20), calendar: Days.cal))
        #expect(!suppression.contains(Fixtures.day(21), calendar: Days.cal))
        #expect(!suppression.contains(Fixtures.day(45), calendar: Days.cal))
        #expect(suppression.contains(Fixtures.day(900), calendar: Days.cal))
        #expect(suppression.intersects(from: Fixtures.day(0), through: Fixtures.day(10), calendar: Days.cal))
        #expect(!suppression.intersects(from: Fixtures.day(21), through: Fixtures.day(59), calendar: Days.cal))
        #expect(suppression.anyOnOrAfter(Fixtures.day(500), calendar: Days.cal))
        #expect(!Suppression.none.anyOnOrAfter(Fixtures.day(0), calendar: Days.cal))
    }

    @Test func perDayFlags_formPeriods_andAFlaggedLastDayStaysOpen() {
        let snaps = [
            Fixtures.snapshot(offset: 0, stress: 1),
            Fixtures.snapshot(offset: 3, stress: 1, suppressed: true),
            Fixtures.snapshot(offset: 9, stress: 1, suppressed: true),
            Fixtures.snapshot(offset: 12, stress: 1),
            Fixtures.snapshot(offset: 20, stress: 1, suppressed: true),
        ]
        let suppression = Suppression(flagsOf: snaps, calendar: Days.cal)
        #expect(suppression.ranges == [
            Suppression.Range(lower: Fixtures.day(3), upper: Fixtures.day(9)),
            Suppression.Range(lower: Fixtures.day(20), upper: nil),
        ])
        // The unlogged days between two flagged days belong to the period.
        #expect(suppression.contains(Fixtures.day(6), calendar: Days.cal))
    }

    /// Four natural cycles, a suppression period with breakthrough bleeding, four natural cycles.
    private static func historyWithAPeriodInTheMiddle() -> (days: [DaySnapshot], context: InsightsContext) {
        let periodDays = Days.periodOffsets(first: -279, cycles: 4).union(Days.periodOffsets(first: -109, cycles: 4))
        var days: [DaySnapshot] = []
        for offset in -279...0 {
            let inSuppression = (-179)...(-110) ~= offset
            let breakthrough = inSuppression && offset % 17 == 0
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)],
                flow: periodDays.contains(offset) ? .medium : (breakthrough ? .light : nil),
                stress: 3))
        }
        let context = InsightsContext(suppression: [SuppressionPeriod(start: Fixtures.day(-179), end: Fixtures.day(-110))])
        return (days, context)
    }

    @Test func aPeriodInTheMiddle_keepsTheNaturalCyclesOnBothSides() throws {
        let (days, context) = Self.historyWithAPeriodInTheMiddle()
        let suppression = Suppression(periods: context.suppression ?? [], calendar: Days.cal)
        let model = try #require(CyclePhaseMapper.cycleModel(from: days, calendar: Days.cal, suppression: suppression))
        func phase(_ offset: Int) -> CyclePhase? {
            CyclePhaseMapper.phase(for: Fixtures.day(offset), in: model.windows, calendar: Days.cal)
        }
        #expect(phase(-279) == .menstrual)          // before the period
        #expect(phase(-109) == .menstrual)          // after it
        #expect(phase(-25) == .menstrual)
        for offset in (-179)...(-110) { #expect(phase(offset) == nil, "suppressed day \(offset) has a phase") }
        // The gap from the last cycle before the period to the first one after it is not a cycle.
        // The cycle that began at -195 has no natural end (its next start lies after the period): no windows.
        for offset in (-195)...(-180) { #expect(phase(offset) == nil, "day \(offset) lies in the bridged gap") }
    }

    @Test func aPeriodInTheMiddle_gatesTheBleedingTrendOnlyForWindowsThatTouchIt() {
        let (days, context) = Self.historyWithAPeriodInTheMiddle()
        let all = InsightsEngine.insights(from: days, asOf: Days.today, dismissed: [], context: context, calendar: Days.cal)
        let bleedingWindows = Set(all.filter { $0.signalKey == "bleeding.frequency" }.map(\.window))
        #expect(bleedingWindows == [.last30, .last90], "windows after the period show the trend; all-time touches it")
        // The symptom trends are untouched in every window.
        #expect(all.contains { $0.signalKey == "symptom.pelvicPain.severity" && $0.window == .allTime })
    }

    @Test func suppressedDays_areLeftOutOfTheBleedingTarget() {
        let (days, context) = Self.historyWithAPeriodInTheMiddle()
        let sorted = days.sorted { $0.day < $1.day }
        let suppression = Suppression(periods: context.suppression ?? [], calendar: Days.cal)
        let table = CorrelationEngine.DayTable(sorted, suppression: suppression, calendar: Days.cal)
        #expect(table.bleedingObserved.filter { !$0 }.count == 70)
        #expect(CorrelationEngine.DayTable(sorted).bleedingObserved.allSatisfy { $0 })
    }

    @Test func explicitPeriods_replaceThePerDayFlags() {
        // Every day flagged (how the apps call the engine today), but the context says "never suppressed".
        let flagged = Fixtures.regularCycleFixture().map { Days.flagged($0, suppressed: true) }
        let today = Fixtures.day(21)
        let legacy = InsightsEngine.insights(from: flagged, asOf: today, dismissed: [], calendar: Days.cal)
        #expect(!legacy.contains { $0.kind == .cyclePhase })
        #expect(!legacy.contains { $0.signalKey == "bleeding.frequency" })
        let natural = InsightsEngine.insights(
            from: flagged, asOf: today, dismissed: [], context: InsightsContext(suppression: []), calendar: Days.cal)
        #expect(natural == InsightsEngine.insights(
            from: Fixtures.regularCycleFixture(), asOf: today, dismissed: [], calendar: Days.cal))
        #expect(natural.contains { $0.kind == .cyclePhase })
    }

    @Test func aSuppressedUser_keepsTheFlareCardAndTheRecommendations() {
        // The rising-severity fixture with the flag on every day: the card is a symptom signal and stays.
        let rising = Fixtures.risingFlareFixture()
        let plain = FlareEngine.flareWarning(from: rising, asOf: Days.today, calendar: Days.cal)
        let flagged = FlareEngine.flareWarning(
            from: rising.map { Days.flagged($0, suppressed: true) }, asOf: Days.today, calendar: Days.cal)
        #expect(!plain.isEmpty)
        #expect(flagged == plain)

        let recs = RecommendationsEngine.recommendations(
            from: Fixtures.suppressedUserCorrelationFixture(), asOf: Days.today, calendar: Days.cal)
        #expect(!recs.isEmpty)
    }

    @Test func whileSuppressed_theFlareCardHasNoCycleNotch() {
        // With a natural cycle the fixture reaches the higher-symptom phase; suppressed from the last
        // period start on, the same data has no current-cycle estimate and so no cycle notch.
        let days = Fixtures.flareProximityFixture(extraHigherPhaseDays: true)
        let natural = FlareEngine.flareWarning(from: days, asOf: Days.today, calendar: Days.cal)
        let lastStart = days.filter { $0.flow != nil }.map(\.day).max() ?? Days.today
        let begin = Days.cal.date(byAdding: .day, value: -3, to: lastStart) ?? lastStart
        let suppressed = FlareEngine.flareWarning(
            from: days, asOf: Days.today, calendar: Days.cal,
            suppression: Suppression(periods: [SuppressionPeriod(start: begin, end: nil)], calendar: Days.cal))
        #expect(natural.count == 1 && suppressed.count == 1)
        if let a = natural.first, let b = suppressed.first {
            #expect(a.confidence >= b.confidence)
            #expect(!b.detail.contains(loc("cycle phase", de: "Zyklusphase")), "no cycle note while suppressed: \(b.detail)")
        }
    }
}

// MARK: - #27 confounding and small samples

@Suite("#27 absent needs evidence, within-phase comparison, exact tests, one finding per pair")
struct ConfoundingTests {

    @Test func absentOnlyWhenTheFactorsPartOfTheLogWasUsed() {
        let symptomOnly = Fixtures.snapshot(offset: 0, symptoms: [SymptomPoint(type: .fatigue, severity: 3)], flow: .light, hasNote: true)
        let lifestyle = Fixtures.snapshot(offset: 1, sleepQuality: .good)
        let walked = Fixtures.snapshot(offset: 2, activityType: .walking)
        for factor in [Factor.activityPresent, .activity(.cardio), .medicationTaken, .prnTaken, .food(.dairy)] {
            #expect(Factor.state(of: factor, on: symptomOnly) == .unobserved, "\(factor.key) on a symptom-only day")
        }
        #expect(Factor.state(of: .activityPresent, on: lifestyle) == .absent)
        #expect(Factor.state(of: .activity(.cardio), on: lifestyle) == .absent)
        #expect(Factor.state(of: .medicationTaken, on: lifestyle) == .absent)
        #expect(Factor.state(of: .prnTaken, on: lifestyle) == .absent)
        #expect(Factor.state(of: .food(.dairy), on: lifestyle) == .unobserved, "no food tag: the food list was not filled in")
        #expect(Factor.state(of: .activity(.cardio), on: walked) == .absent)
        #expect(Factor.state(of: .activity(.walking), on: walked) == .present)
        #expect(Factor.state(of: .medicationTaken, on: walked) == .absent)
    }

    // MARK: Exact tests against brute force

    /// Every way to pick `k` of `n` indices.
    private static func subsets(_ n: Int, _ k: Int) -> [[Int]] {
        if k == 0 { return [[]] }
        if n < k { return [] }
        return subsets(n - 1, k) + subsets(n - 1, k - 1).map { $0 + [n - 1] }
    }

    /// The exact two-sided p by enumerating every relabelling within each stratum.
    private static func bruteForceRankP(_ strata: [CorrelationStats.RankStratum]) -> Double {
        var outcomes: [(u: Double, weight: Double)] = [(0, 1)]
        var observed = 0.0, pairs = 0.0
        for stratum in strata {
            let pooled = stratum.present + stratum.absent
            let m = stratum.present.count
            let picks = subsets(pooled.count, m)
            var next: [(u: Double, weight: Double)] = []
            for outcome in outcomes {
                for pick in picks {
                    let chosen = Set(pick)
                    let present = pick.map { pooled[$0] }
                    let absent = pooled.indices.filter { !chosen.contains($0) }.map { pooled[$0] }
                    let u = CorrelationStats.rankSummary(present: present, absent: absent)?.u ?? 0
                    next.append((outcome.u + u, outcome.weight / Double(picks.count)))
                }
            }
            outcomes = next
            observed += CorrelationStats.rankSummary(present: stratum.present, absent: stratum.absent)?.u ?? 0
            pairs += Double(m * stratum.absent.count)
        }
        let distance = abs(observed - pairs / 2)
        return outcomes.filter { abs($0.u - pairs / 2) >= distance - 1e-9 }.reduce(0) { $0 + $1.weight }
    }

    @Test func exactRankTest_knownValue_completeSeparation() {
        // 3 against 4 with no overlap: 2 of the C(7,3) = 35 relabellings are this extreme.
        let stratum = CorrelationStats.RankStratum(present: [1, 2, 3], absent: [4, 5, 6, 7])
        #expect(abs(CorrelationStats.exactRankP([stratum]) - 2.0 / 35.0) < 1e-12)
        #expect(abs(CorrelationStats.stratifiedRankP([stratum]) - 2.0 / 35.0) < 1e-12, "small samples get the exact test")
        // The normal approximation says 0.034 here: too small.
        #expect(CorrelationStats.mannWhitneyP(present: [1, 2, 3], absent: [4, 5, 6, 7]) < 0.04)
    }

    @Test func exactRankTest_matchesBruteForce_withTiesAndStrata() {
        var rng = SplitMix(state: 2026_12)
        for _ in 0..<60 {
            let strataCount = 1 + Int(rng.next() % 2)
            var strata: [CorrelationStats.RankStratum] = []
            for _ in 0..<strataCount {
                let m = 1 + Int(rng.next() % 4), n = 1 + Int(rng.next() % 4)
                strata.append(CorrelationStats.RankStratum(
                    present: (0..<m).map { _ in Double(rng.next() % 5) },
                    absent: (0..<n).map { _ in Double(rng.next() % 5) }))
            }
            let exact = CorrelationStats.exactRankP(strata)
            #expect(abs(exact - Self.bruteForceRankP(strata)) < 1e-9, "\(strata.map { ($0.present, $0.absent) })")
            #expect(exact > 0 && exact <= 1)
        }
    }

    @Test func doubledUDistribution_sumsToOne_andIsSymmetricWithoutTies() {
        let distribution = CorrelationStats.doubledUDistribution(present: [1, 3, 5, 7], absent: [2, 4, 6, 8, 10])
        #expect(abs(distribution.reduce(0, +) - 1) < 1e-12)
        #expect(distribution.count == 2 * 4 * 5 + 1)
        for index in distribution.indices {
            #expect(abs(distribution[index] - distribution[distribution.count - 1 - index]) < 1e-12)
        }
    }

    @Test func largeSamples_keepTheNormalApproximation_bitForBit() {
        let present = (0..<15).map { Double($0 % 7) }, absent = (0..<50).map { Double(($0 * 3) % 8) }
        let stratum = CorrelationStats.RankStratum(present: present, absent: absent)
        #expect(CorrelationStats.stratifiedRankP([stratum]) == CorrelationStats.mannWhitneyP(present: present, absent: absent))
        #expect(CorrelationStats.stratifiedRanks([stratum])?.delta == CorrelationStats.cliffsDelta(present: present, absent: absent))
        #expect(CorrelationStats.stratifiedMeanDifference([stratum]) == CorrelationStats.meanDifference(present: present, absent: absent))
    }

    @Test func stratifiedTables_oneStratumIsFisher_twoStrataMatchBruteForce() throws {
        let one = CorrelationStats.TableStratum(a: 6, b: 2, c: 1, d: 9)
        #expect(CorrelationStats.stratifiedExactTableP([one]) == CorrelationStats.fisherExactTwoTailed(a: 6, b: 2, c: 1, d: 9))
        #expect(CorrelationStats.stratifiedRiskDifference([one]) == CorrelationStats.riskDifference(a: 6, b: 2, c: 1, d: 9))
        #expect(CorrelationStats.stratifiedRiskRatio([one]) == CorrelationStats.riskRatio(a: 6, b: 2, c: 1, d: 9))

        // Two strata: enumerate both upper-left cells.
        let strata = [CorrelationStats.TableStratum(a: 3, b: 1, c: 1, d: 4), CorrelationStats.TableStratum(a: 2, b: 2, c: 0, d: 5)]
        func choose(_ n: Int, _ k: Int) -> Double {
            k < 0 || k > n ? 0 : (0..<k).reduce(1.0) { $0 * Double(n - $1) / Double($1 + 1) }
        }
        func probability(_ t: CorrelationStats.TableStratum, a: Int) -> Double {
            let c1 = t.a + t.c
            return choose(t.factorDays, a) * choose(t.otherDays, c1 - a) / choose(t.total, c1)
        }
        var bySum: [Int: Double] = [:]
        for a1 in 0...strata[0].factorDays { for a2 in 0...strata[1].factorDays {
            bySum[a1 + a2, default: 0] += probability(strata[0], a: a1) * probability(strata[1], a: a2)
        } }
        let observed = bySum[strata[0].a + strata[1].a] ?? 0
        let brute = bySum.values.filter { $0 <= observed * (1 + 1e-7) }.reduce(0, +)
        #expect(abs(CorrelationStats.stratifiedExactTableP(strata) - brute) < 1e-9)
        // Mantel–Haenszel by hand: weights 4·5/9 and 4·5/9.
        let rd = try #require(CorrelationStats.stratifiedRiskDifference(strata))
        #expect(abs(rd - ((0.75 - 0.2) + (0.5 - 0.0)) / 2) < 1e-12)
        // A stratum with only one group says nothing and is left out.
        let lopsided = strata + [CorrelationStats.TableStratum(a: 4, b: 4, c: 0, d: 0)]
        #expect(CorrelationStats.stratifiedExactTableP(lopsided) == CorrelationStats.stratifiedExactTableP(strata))
    }

    // MARK: The confounding itself

    /// Six regular cycles. Pain is high in the luteal days and low otherwise, whatever was eaten; dairy
    /// is logged on three of four luteal days and on few other days. Across the whole history dairy and
    /// pain go together strongly; within a phase they do not at all.
    static func dairyOnlyInTheLutealPhase() -> [DaySnapshot] {
        let periodDays = Days.periodOffsets(first: -167, cycles: 6)
        return (-167...0).map { offset in
            let cycleDay = (offset + 167) % 28
            let luteal = cycleDay >= 17
            let dairy = luteal ? cycleDay % 4 != 0 : cycleDay % 7 == 5
            return Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: luteal ? 7 : 2)],
                flow: periodDays.contains(offset) ? .medium : nil,
                foodTags: dairy ? [.dairy] : [.other])
        }
    }

    @Test func aFactorThatOnlyFollowsThePhase_isNotAFinding() {
        let days = Self.dairyOnlyInTheLutealPhase()
        let cards = CorrelationEngine.insights(from: days, asOf: Days.today, calendar: Days.cal)
        #expect(!cards.contains { $0.signalKey.contains("food.") && $0.signalKey.contains("pelvicPain") },
                "food and pain only share the phase: \(cards.map(\.signalKey))")
        #expect(cards.contains { $0.signalKey == "correlation.cyclePhase.luteal.symptom.pelvicPain" },
                "the phase itself is the finding: \(cards.map(\.signalKey))")

        // The same days WITHOUT any bleeding (no cycle model, one stratum): the food pair is found.
        // This is the result the within-phase comparison removes.
        let noCycle = days.map { snap in
            DaySnapshot(day: snap.day, symptoms: snap.symptoms, pain: [], flow: nil, clots: false, foodTags: snap.foodTags,
                        activityType: nil, activityMinutes: nil, activityIntensity: nil, sleepHours: nil, sleepQuality: nil,
                        medicationsTaken: [], tookPRN: false, stress: nil, mood: nil, hasNote: false, suppressed: false)
        }
        let unstratified = CorrelationEngine.insights(from: noCycle, asOf: Days.today, calendar: Days.cal)
        #expect(unstratified.contains { $0.signalKey.hasPrefix("correlation.food.dairy") && $0.signalKey.hasSuffix("symptom.pelvicPain") })
    }

    @Test func aFindingComparedWithinPhases_saysSo_inBothLanguages() throws {
        // Dairy days are 4 points higher in EVERY phase.
        let periodDays = Days.periodOffsets(first: -167, cycles: 6)
        let days: [DaySnapshot] = (-167...0).map { offset in
            let dairy = (offset + 167) % 3 == 0
            return Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: dairy ? 7 : 3)],
                flow: periodDays.contains(offset) ? .medium : nil,
                foodTags: dairy ? [.dairy] : [.other])
        }
        for language in InsightLanguage.allCases {
            try InsightLanguage.$override.withValue(language) {
                let cards = CorrelationEngine.insights(from: days, asOf: Days.today, calendar: Days.cal)
                let card = try #require(cards.first { $0.signalKey == "correlation.food.dairy.symptom.pelvicPain" })
                #expect(card.detail.contains(language == .de ? "innerhalb derselben geschätzten Zyklusphase" : "within the same estimated cycle phase"))
                #expect(card.detail.contains(language == .de ? "An den Tagen, an denen du" : "Among the days you logged"))
                #expect(Days.violation(card, language) == nil, "\(language): \(card.detail)")
            }
        }
    }

    // MARK: One finding per factor and target

    /// (factor without lag, target) of a correlation card.
    static func pair(_ signalKey: String) -> String {
        var parts = signalKey.split(separator: ".").map(String.init)
        if parts.first == "emerging" { parts.removeFirst() }
        parts.removeFirst()                                   // "correlation"
        parts.removeAll { $0 == "lag1" || $0 == "lag2" }
        return parts.joined(separator: ".")
    }

    @Test func atMostOneCardPerFactorAndTarget_overEveryFixture() {
        var fixtures: [(String, [DaySnapshot], Date)] = GoldenScenarios.all.map { ($0.name, $0.days, $0.today) }
        fixtures.append(("strong", Fixtures.strongAssociationFixture(), Days.today))
        fixtures.append(("twoFactors", Fixtures.twoFactorsSameBleedingTargetFixture(), Days.today))
        var cardsSeen = 0
        for (name, days, today) in fixtures {
            let cards = CorrelationEngine.insights(from: days, asOf: today, calendar: GoldenCodec.calendar)
            let pairs = cards.map { Self.pair($0.signalKey) }
            #expect(Set(pairs).count == pairs.count, "\(name): \(cards.map(\.signalKey))")
            cardsSeen += cards.count
        }
        #expect(cardsSeen > 5)
    }

    @Test func strongPair_isShownOnce_notOncePerArm() {
        // Dairy days: pelvic pain logged with severity 7; other days: logged with 2. Before, a pair
        // whose two arms both passed could take two of the five places.
        let cards = CorrelationEngine.insights(from: Fixtures.strongAssociationFixture(), asOf: Days.today, calendar: Days.cal)
        #expect(cards.filter { Self.pair($0.signalKey) == "food.dairy.symptom.pelvicPain" }.count == 1)
    }

    @Test func anyActivityAndTheOneActivity_areOneFinding() {
        // Walking is the only activity ever logged, so "activity" and "walking" are the same days.
        let days: [DaySnapshot] = (0..<60).map { i in
            let walked = i % 2 == 0
            return Fixtures.snapshot(
                offset: -i, symptoms: [SymptomPoint(type: .fatigue, severity: walked ? 2 : 7)],
                activityType: walked ? .walking : nil, sleepQuality: .good)
        }
        let cards = CorrelationEngine.insights(from: days, asOf: Days.today, calendar: Days.cal)
        let activityCards = cards.filter { $0.signalKey.contains("activity.") && $0.signalKey.hasSuffix("symptom.fatigue") }
        #expect(activityCards.count == 1, "\(cards.map(\.signalKey))")
    }

    // MARK: Phase associations against the other cycle days

    @Test func aSymptomLoggedEveryDay_isNoPhaseAssociation_oneLoggedInOnePhaseIs() throws {
        let periodDays = Days.periodOffsets(first: -167, cycles: 6)
        let days: [DaySnapshot] = (-167...0).map { offset in
            let luteal = (offset + 167) % 28 >= 17
            var symptoms = [SymptomPoint(type: .fatigue, severity: 4)]            // every day
            if luteal { symptoms.append(SymptomPoint(type: .headache, severity: 5)) }
            return Fixtures.snapshot(offset: offset, symptoms: symptoms, flow: periodDays.contains(offset) ? .medium : nil)
        }
        let cards = CyclePhaseMapper.insights(from: days, asOf: Days.today, calendar: Days.cal)
        #expect(!cards.contains { $0.signalKey.hasSuffix("symptom.fatigue") }, "logged everywhere: no phase stands out")
        let headache = cards.filter { $0.signalKey.hasSuffix("symptom.headache") }
        #expect(headache.map(\.signalKey) == ["cyclePhase.luteal.symptom.headache"])
        let card = try #require(headache.first)
        #expect(card.detail.contains("compared with 0 of"))
        #expect(card.sampleSize >= CyclePhaseMapper.minLoggedInPhase)
        InsightLanguage.$override.withValue(.de) {
            for card in CyclePhaseMapper.insights(from: days, asOf: Days.today, calendar: Days.cal) {
                #expect(Days.violation(card, .de) == nil, "\(card.detail)")
            }
        }
    }

    // MARK: The trend band follows the scale

    @Test func directionBand_isFivePercentOfTheScale() {
        #expect(TrendsEngine.directionBand(forScaleRange: TrendsEngine.tenPointScaleRange) == TrendsEngine.directionBand)
        #expect(abs(TrendsEngine.directionBand(forScaleRange: TrendsEngine.moodScaleRange) - 0.2) < 1e-12)

        // Mood 3.0 in the week before, 3.4 in the last week: a tenth of the whole scale.
        var days: [DaySnapshot] = []
        for i in 0..<7 { days.append(Fixtures.snapshot(offset: -i, stress: i < 3 ? 6 : 5, mood: i < 3 ? 4 : 3)) }   // mean 3.43 / 5.43
        for i in 7..<14 { days.append(Fixtures.snapshot(offset: -i, stress: 5, mood: 3)) }
        let trends = TrendsEngine.trends(from: days, asOf: Days.today, calendar: Days.cal).filter { $0.window == .last7 }
        let mood = trends.first { $0.signalKey == "factor.mood.mean" }
        let stress = trends.first { $0.signalKey == "factor.stress.mean" }
        #expect(mood?.detail.contains("higher than the prior period") == true, "\(mood?.detail ?? "-")")
        // The same 0.43 on the 0…10 stress scale stays inside its band of 0.5.
        #expect(stress?.detail.contains("about the same as the prior period") == true, "\(stress?.detail ?? "-")")
    }
}

// MARK: - #26 the day before and two days before

@Suite("#26 lagged associations")
struct LaggedAssociationTests {

    /// Dairy on every third day; pelvic pain is high the day AFTER a dairy day and low otherwise.
    static func painTheDayAfterDairy(days count: Int = 90) -> [DaySnapshot] {
        (0..<count).map { i in
            let offset = i - count + 1
            let dairy = i % 3 == 0
            let dayAfterDairy = i % 3 == 1
            return Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: dayAfterDairy ? 7 : 2)],
                foodTags: dairy ? [.dairy] : [.other])
        }
    }

    @Test func theDayAfter_isFound_keyed_andWordedAsADescription() throws {
        let days = Self.painTheDayAfterDairy()
        let cards = CorrelationEngine.insights(from: days, asOf: Days.today, calendar: Days.cal)
        let card = try #require(cards.first { $0.signalKey == "correlation.food.dairy.lag1.symptom.pelvicPain" },
                                "\(cards.map(\.signalKey))")
        #expect(card.headline == "Higher pelvic pain severity possibly associated with logging dairy the day before")
        #expect(card.detail.contains("the day after you logged dairy"))
        #expect(card.detail.contains("a descriptive co-occurrence only"))
        #expect(Days.violation(card, .en) == nil)
        // One card for dairy and pelvic pain, not one per lag.
        #expect(cards.filter { ConfoundingTests.pair($0.signalKey) == "food.dairy.symptom.pelvicPain" }.count == 1)
    }

    @Test func germanWording_ofEveryLag_passesTheGermanRules() {
        InsightLanguage.$override.withValue(.de) {
            var lagsSeen: Set<Int> = []
            for shift in 0...2 {
                // The pain follows dairy by `shift` days.
                let days: [DaySnapshot] = (0..<90).map { i in
                    Fixtures.snapshot(
                        offset: i - 89,
                        symptoms: [SymptomPoint(type: .pelvicPain, severity: i % 3 == shift ? 7 : 2)],
                        foodTags: i % 3 == 0 ? [.dairy] : [.other])
                }
                for card in CorrelationEngine.insights(from: days, asOf: Days.today, calendar: Days.cal) {
                    #expect(Days.violation(card, .de) == nil, "\(card.headline) / \(card.detail)")
                    if card.signalKey.contains(".lag1.") { lagsSeen.insert(1) }
                    else if card.signalKey.contains(".lag2.") { lagsSeen.insert(2) }
                    else { lagsSeen.insert(0) }
                }
            }
            #expect(lagsSeen == [0, 1, 2])
        }
    }

    @Test func aLaggedFinding_isNoRecommendation_andNoActiveFactor() {
        let days = Self.painTheDayAfterDairy()
        let analysis = CorrelationEngine.analyze(from: days, asOf: Days.today, calendar: Days.cal)
        let lagged = analysis.findings.filter { $0.lagDays > 0 }
        #expect(!lagged.isEmpty)
        let recs = RecommendationsEngine.recommendations(from: days, asOf: Days.today, calendar: Days.cal, findings: analysis.findings)
        #expect(!recs.contains { $0.signalKey.contains("lag") }, "\(recs.map(\.signalKey))")
        #expect(recs.count == analysis.findings.filter { $0.lagDays == 0 }.count || recs.count <= RecommendationsEngine.topN)
        let all = InsightsEngine.insights(from: days, asOf: Days.today, dismissed: [], calendar: Days.cal)
        #expect(!all.contains { $0.kind == .recommendation && $0.signalKey.contains("lag") })
    }

    @Test func aDayWithoutASnapshotBefore_isUnobservedForTheLag() {
        let snaps = [Fixtures.snapshot(offset: 0, stress: 1), Fixtures.snapshot(offset: 1, stress: 1), Fixtures.snapshot(offset: 4, stress: 1)]
        let index = CorrelationEngine.EarlierDayIndex(snaps, calendar: Days.cal)
        #expect(index.index(of: 1, daysBefore: 1) == 0)
        #expect(index.index(of: 2, daysBefore: 1) == nil)      // day 3 was not logged
        #expect(index.index(of: 2, daysBefore: 2) == nil)      // day 2 was not logged
        #expect(index.index(of: 0, daysBefore: 1) == nil)
    }

    @Test func lags_areNotTestedForThePhaseOrForMedication() {
        for scenario in GoldenScenarios.all {
            let cards = CorrelationEngine.insights(from: scenario.days, asOf: scenario.today, calendar: GoldenCodec.calendar)
            for card in cards where card.signalKey.contains(".lag") {
                #expect(!card.signalKey.contains("cyclePhase") && !card.signalKey.contains("medication") && !card.signalKey.contains("prn"))
            }
        }
    }
}

// MARK: - #30 medications, pain regions, sleep hours, activity minutes, clots

@Suite("#30 cards for medications, pain regions, sleep hours, activity minutes and clots")
struct LoggedDataEngineTests {

    static let medication = UUID(uuidString: "0A000000-0000-4000-8000-00000000000A")!

    /// 80 days of pelvic pain: 6 before the first logged day of the medication (day -39), 4 from then on.
    static func medicationHistory(firstLogged: Int = -39) -> [DaySnapshot] {
        (-79...0).map { offset in
            Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: offset < firstLogged ? 6 : 4)],
                medicationsTaken: offset >= firstLogged ? [medication] : [])
        }
    }

    private func cards(_ days: [DaySnapshot], names: [UUID: String] = [:]) -> [Insight] {
        InsightsEngine.insights(
            from: days, asOf: Days.today, dismissed: [], context: InsightsContext(medicationNames: names), calendar: Days.cal)
    }

    @Test func medication_beforeAndAfterTheFirstLoggedDay_describesTwoAverages() throws {
        let key = "medication.\(Self.medication.uuidString.lowercased()).beforeAfter"
        let card = try #require(cards(Self.medicationHistory(), names: [Self.medication: "Demo tablet"]).first { $0.signalKey == key })
        #expect(card.kind == .trend && card.window == .allTime)
        #expect(card.headline == "Pelvic pain severity before and after you first logged Demo tablet")
        #expect(card.detail.contains("averaged 6.0 across 30 logged days in the 30 days before you first logged Demo tablet"))
        #expect(card.detail.contains("and 4.0 across 30 logged days in the 30 days from that day on"))
        #expect(card.detail.contains("says nothing about the medication itself"))
        #expect(card.sampleSize == 60)
    }

    @Test func medication_withoutAName_isNumbered_andTheNameNeverReachesTheClaimsScan() throws {
        let unnamed = try #require(cards(Self.medicationHistory()).first { $0.signalKey.hasPrefix("medication.") })
        #expect(unnamed.headline.hasSuffix("you first logged Medication 1"))
        #expect(!unnamed.headline.unicodeScalars.contains { $0.value == 0xE000 || $0.value == 0xE001 })
        // A name made of words the scan forbids in engine copy still shows the card, unchanged.
        let named = try #require(cards(Self.medicationHistory(), names: [Self.medication: "  Cure-all\nforte  "]).first { $0.signalKey.hasPrefix("medication.") })
        #expect(named.headline.hasSuffix("you first logged Cure-allforte"))
        // A very long name is cut.
        let long = String(repeating: "x", count: 200)
        let cut = try #require(cards(Self.medicationHistory(), names: [Self.medication: long]).first { $0.signalKey.hasPrefix("medication.") })
        #expect(cut.headline.hasSuffix(String(repeating: "x", count: LoggedDataEngine.maxNameLength)))
        // The card as the gate sees it (placeholder in place) is clean in both languages.
        for language in InsightLanguage.allCases {
            InsightLanguage.$override.withValue(language) {
                for card in LoggedDataEngine.insights(from: Self.medicationHistory(), asOf: Days.today, calendar: Days.cal) {
                    #expect(Days.violation(card, language) == nil, "\(language): \(card.headline) / \(card.detail)")
                }
            }
        }
    }

    @Test func medication_needsBothWindowsComplete_andEnoughReadings() {
        // First logged 10 days ago: the 30 days after are not over.
        #expect(!cards(Self.medicationHistory(firstLogged: -10)).contains { $0.signalKey.hasPrefix("medication.") })
        // First logged on the first day of the log: nothing before.
        #expect(!cards(Self.medicationHistory(firstLogged: -79)).contains { $0.signalKey.hasPrefix("medication.") })
        // Four readings before: below the floor of five.
        let sparse = Self.medicationHistory().filter { snap in
            let offset = Days.cal.dateComponents([.day], from: Days.today, to: snap.day).day ?? 0
            return offset >= -43
        }
        #expect(!cards(sparse).contains { $0.signalKey.hasPrefix("medication.") })
    }

    @Test func medication_cardsAreCapped_newestFirst() {
        let ids = (1...5).map { UUID(uuidString: "0B000000-0000-4000-8000-00000000000\($0)")! }
        // Medication k is first logged on day -100 + 10k.
        let days: [DaySnapshot] = (-160...0).map { offset in
            let taken = ids.enumerated().filter { offset >= -100 + 10 * ($0.offset + 1) }.map(\.element)
            return Fixtures.snapshot(offset: offset, symptoms: [SymptomPoint(type: .fatigue, severity: 5)], medicationsTaken: taken)
        }
        let cards = LoggedDataEngine.medicationCards(days, today0: Days.today, calendar: Days.cal)
        #expect(cards.count == LoggedDataEngine.medicationLimit)
        #expect(cards.map(\.signalKey) == [ids[4], ids[3], ids[2]].map { "medication.\($0.uuidString.lowercased()).beforeAfter" })
        let resolved = LoggedDataEngine.resolveMedicationNames(in: cards, names: [:])
        #expect(resolved.map { String($0.headline.suffix(12)) } == ["Medication 5", "Medication 4", "Medication 3"])
    }

    /// Bleeding on five days of every 28, clots on the first `clots` of them.
    static func bleedingHistory(cycles: Int, clots: Int) -> [DaySnapshot] {
        (0..<cycles * 28).map { back in
            let day = 27 - back % 28            // the last period began 27 days ago
            return Fixtures.snapshot(offset: -back, flow: day < 5 ? .medium : nil, clots: day < clots, stress: 3)
        }
    }

    private func clots(_ days: [DaySnapshot], _ periods: [SuppressionPeriod]? = nil) -> [Insight] {
        InsightsEngine.insights(
            from: days, asOf: Days.today, dismissed: [], context: InsightsContext(suppression: periods), calendar: Days.cal
        ).filter { $0.signalKey == "bleeding.clots.frequency" }
    }

    @Test func clots_loggedOnXOfTheLastBleedingDays() throws {
        let card = try #require(clots(Self.bleedingHistory(cycles: 4, clots: 2)).first)
        #expect(card.kind == .trend && card.window == .allTime && card.sampleSize == 10 && card.points.isEmpty)
        #expect(card.headline == "Clots logged on 4 of the last 10 bleeding days")
        #expect(card.detail == "You logged clots on 4 of your last 10 bleeding days and on 4 of the 10 bleeding days before."
            + " On the other bleeding days, nothing was logged about clots.")
        // One period: no days before to compare with, and with an entry on every day no "other" days.
        let short = try #require(clots(Self.bleedingHistory(cycles: 1, clots: 5)).first)
        #expect(short.detail == "You logged clots on 5 of your last 5 bleeding days.")
        InsightLanguage.$override.withValue(.de) {
            let german = clots(Self.bleedingHistory(cycles: 4, clots: 2)).first
            #expect(german?.headline == "Blutklümpchen an 4 der letzten 10 Blutungstage eingetragen")
            #expect(german?.detail == "Du hast Blutklümpchen an 4 deiner letzten 10 Blutungstage eingetragen und an 4 der 10 Blutungstage davor."
                + " An den anderen Blutungstagen ist nichts zu Blutklümpchen eingetragen.")
        }
    }

    @Test func clots_needAnEntryAndFiveBleedingDays() {
        // No clots entry is not "no clots": no card.
        #expect(clots(Self.bleedingHistory(cycles: 4, clots: 0)).isEmpty)
        // Four bleeding days are too few.
        #expect(clots((0..<4).map { Fixtures.snapshot(offset: -$0, flow: .heavy, clots: true) }).isEmpty)
        // Clots without logged bleeding are not a bleeding day.
        #expect(clots((0..<10).map { Fixtures.snapshot(offset: -$0, clots: true) }).isEmpty)
    }

    @Test func clots_countOnlySinceTheLastSuppressionPeriod() throws {
        let days = Self.bleedingHistory(cycles: 4, clots: 2)
        // Suppressed today: no card.
        #expect(clots(days, [SuppressionPeriod(start: Fixtures.day(-10))]).isEmpty)
        // A period between the third-last and the second-last bleeding: ten bleeding days since then.
        let since = try #require(clots(days, [SuppressionPeriod(start: Fixtures.day(-70), end: Fixtures.day(-60))]).first)
        #expect(since.detail == "You logged clots on 4 of your last 10 bleeding days. On the other bleeding days, nothing was logged about clots.")
        // It ended after the last bleeding: nothing to describe yet.
        #expect(clots(days, [SuppressionPeriod(start: Fixtures.day(-20), end: Fixtures.day(-2))]).isEmpty)
        // The per-day flags work the same way.
        #expect(clots(days.map { Days.flagged($0, suppressed: true) }).isEmpty)
    }

    @Test func painRegion_loggedOnXOfTheLast30Days() throws {
        var days: [DaySnapshot] = []
        for offset in -59...0 {
            var pain: [PainPoint] = []
            if offset > -30, offset % 3 == 0 { pain.append(PainPoint(region: .lowerBack, severity: 6)) }      // 10 days
            if offset <= -30, offset % 10 == 0 { pain.append(PainPoint(region: .lowerBack, severity: 2)) }   // 3 days before
            if offset > -30, offset % 15 == 0 { pain.append(PainPoint(region: .hips, severity: nil)) }       // 2 days: below the floor
            days.append(Fixtures.snapshot(offset: offset, pain: pain, stress: 2))
        }
        let cards = LoggedDataEngine.resolveMedicationNames(
            in: LoggedDataEngine.regionCards(days, today0: Days.today, calendar: Days.cal), names: [:])
        #expect(cards.map(\.signalKey) == ["pain.lowerBack.frequency"])
        let card = try #require(cards.first)
        #expect(card.kind == .trend && card.window == .last30 && card.sampleSize == 10)
        #expect(card.headline == "Lower back: pain logged on 10 of the last 30 days")
        #expect(card.detail == "You marked this area on 10 of the last 30 days and on 3 of the 30 days before. "
            + "The marked severity averaged 6.0 across 10 days with a severity.")
        // A log that does not reach back 60 days says nothing about "the 30 days before".
        let short = days.filter { $0.day > Fixtures.day(-30) }
        let shortCard = try #require(LoggedDataEngine.regionCards(short, today0: Days.today, calendar: Days.cal).first)
        #expect(!shortCard.detail.contains("days before"))
    }

    @Test func everyRegionName_passesTheClaimsRules_inBothLanguages() {
        for language in InsightLanguage.allCases {
            InsightLanguage.$override.withValue(language) {
                for region in BodyRegion.allCases {
                    let days = (-40...0).map { Fixtures.snapshot(offset: $0, pain: [PainPoint(region: region, severity: 4)]) }
                    let cards = LoggedDataEngine.regionCards(days, today0: Days.today, calendar: Days.cal)
                    #expect(cards.count == 1)
                    // The sentence around the name passes the rules; the name itself is put in after the
                    // gate ("Shoulder" contains "should", which the scan forbids in engine sentences).
                    for card in cards { #expect(Days.violation(card, language) == nil, "\(language) \(region): \(card.headline) / \(card.detail)") }
                    #expect(HonestyGate.apply(cards, dismissed: []).count == 1, "\(region) must not be dropped by the gate")
                    let shown = LoggedDataEngine.resolveMedicationNames(in: cards, names: [:])
                    #expect(shown.first?.headline.hasPrefix(region.displayName + ":") == true, "\(shown.first?.headline ?? "-")")
                }
            }
        }
    }

    /// Fatigue is higher after short nights and lower after long activity.
    static func sleepAndActivityHistory() -> [DaySnapshot] {
        (0..<45).map { i in
            let hours: Double = [5.0, 7.0, 9.0][i % 3]
            let minutes: Double = [20, 45, 90][(i / 3) % 3]
            let fatigue = (hours < 6 ? 7 : (hours <= 8 ? 5 : 3))
            return Fixtures.snapshot(
                offset: -i, symptoms: [SymptomPoint(type: .fatigue, severity: fatigue)],
                activityType: .walking, activityMinutes: minutes, sleepHours: hours)
        }
    }

    @Test func sleepHours_inThreeBands() throws {
        let cards = LoggedDataEngine.bandCards(Self.sleepAndActivityHistory())
        let sleep = try #require(cards.first { $0.signalKey == "sleep.hours.bands.symptom.fatigue" })
        #expect(sleep.headline == "Fatigue severity by hours of sleep")
        #expect(sleep.detail.hasPrefix("Average severity was 7.0 across 15 days with under 6 hours of sleep, "
            + "5.0 across 15 days with 6 to 8 hours of sleep and 3.0 across 15 days with over 8 hours of sleep."))
        #expect(sleep.confidence == .medium && sleep.sampleSize == 45)
        // Activity minutes are spread evenly over the fatigue levels here: the bands do not differ, no card.
        #expect(!cards.contains { $0.signalKey.hasPrefix("activity.minutes.bands") })
    }

    @Test func bands_needTwoGroupsOfFiveDays_andADifferenceOfAPoint() {
        // Only one band has five days.
        let oneBand: [DaySnapshot] = (0..<12).map { i in
            Fixtures.snapshot(offset: -i, symptoms: [SymptomPoint(type: .fatigue, severity: 5)], sleepHours: i < 3 ? 5 : 7)
        }
        #expect(LoggedDataEngine.bandCards(oneBand).isEmpty)
        // Two bands, the same level.
        let flat: [DaySnapshot] = (0..<20).map { i in
            Fixtures.snapshot(offset: -i, symptoms: [SymptomPoint(type: .fatigue, severity: 5)], sleepHours: i % 2 == 0 ? 5 : 7)
        }
        #expect(LoggedDataEngine.bandCards(flat).isEmpty)
        // Band edges: 6 and 8 hours are in the middle band.
        let edges: [DaySnapshot] = (0..<20).map { i in
            Fixtures.snapshot(offset: -i, symptoms: [SymptomPoint(type: .fatigue, severity: i % 2 == 0 ? 8 : 2)],
                              activityType: .walking, activityMinutes: i % 2 == 0 ? 30 : 61, sleepHours: i % 2 == 0 ? 6 : 8.5)
        }
        let cards = LoggedDataEngine.bandCards(edges)
        #expect(cards.first { $0.signalKey.hasPrefix("sleep.") }?.detail.contains("8.0 across 10 days with 6 to 8 hours of sleep") == true)
        #expect(cards.first { $0.signalKey.hasPrefix("activity.") }?.detail.contains("8.0 across 10 days with 30 to 60 minutes of activity and 2.0 across 10 days with over 60 minutes of activity") == true)
    }

    @Test func everySentence_passesTheGate_inEnglishAndGerman() {
        var seen = 0
        for language in InsightLanguage.allCases {
            InsightLanguage.$override.withValue(language) {
                for symptom in SymptomType.allCases {
                    // One history that produces all four cards for this symptom.
                    let days: [DaySnapshot] = (-79...0).map { offset in
                        let i = offset + 79
                        let hours: Double = [5.0, 7.0, 9.0][i % 3]
                        return Fixtures.snapshot(
                            offset: offset,
                            symptoms: [SymptomPoint(type: symptom, severity: hours < 6 ? 7 : (i % 2 == 0 ? 4 : 2))],
                            pain: i % 2 == 0 ? [PainPoint(region: .lowerAbdomenPelvis, severity: 5)] : [],
                            activityType: .walking, activityMinutes: i % 2 == 0 ? 20 : 75, sleepHours: hours,
                            medicationsTaken: offset >= -39 ? [Self.medication] : [])
                    }
                    let raw = LoggedDataEngine.insights(from: days, asOf: Days.today, calendar: Days.cal)
                    #expect(Set(raw.map { $0.signalKey.split(separator: ".").first.map(String.init) ?? "" })
                        == ["medication", "pain", "sleep", "activity"], "\(symptom): \(raw.map(\.signalKey))")
                    // The gate keeps every one of them (it would drop a card with a forbidden term).
                    #expect(HonestyGate.apply(raw, dismissed: []).count == raw.count)
                    for card in raw {
                        #expect(Days.violation(card, language) == nil, "\(language): \(card.headline) / \(card.detail)")
                        seen += 1
                    }
                    // German percent signs, anglicisms etc. are covered by the German rules above; the
                    // resolved card has no placeholder left.
                    for card in LoggedDataEngine.resolveMedicationNames(in: raw, names: [:]) {
                        #expect(!card.detail.unicodeScalars.contains { $0.value == 0xE000 || $0.value == 0xE001 })
                    }
                }
            }
        }
        #expect(seen >= 2 * SymptomType.allCases.count * 4)
    }
}

/// SplitMix64, as in the golden-vector generator.
private struct SplitMix {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
