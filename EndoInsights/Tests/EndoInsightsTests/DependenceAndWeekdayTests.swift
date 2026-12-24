// GitHub issue #27 — days are not independent, and both habits and symptoms follow the week.
//
// Two parts: the dependence estimate on small examples with a known answer, and a simulation of loggers
// whose days resemble the day before, or whose weekends differ, while nothing goes with anything.
// Before the correction the same simulation (400 loggers) gave a chance finding to 42 % of the loggers
// after 30 days and 58 % after 60 when days resemble the day before, and to 20 % after 60 days and 71 %
// after 120 when only the weekend differs.
// Kotlin mirror: `DependenceAndWeekdayTests.kt`, with the same sequences and the same bars.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#27 day-to-day dependence and weekdays")
struct DependenceAndWeekdayTests {

    // MARK: The dependence estimate

    private func days(_ present: [Bool], _ values: [Double], step: Int = 1) -> [CorrelationStats.PairedDay] {
        present.indices.map {
            CorrelationStats.PairedDay(stratum: 0, level: 0, dayNumber: $0 * step, isPresent: present[$0], value: values[$0])
        }
    }

    @Test func alternatingDays_areTreatedAsIndependent() {
        let present = (0..<40).map { $0 % 2 == 0 }
        let inflation = CorrelationStats.varianceInflation(days(present, present.map { $0 ? 7 : 2 }), strataCount: 1)
        #expect(inflation == 1)
    }

    @Test func oneChangeInTheMiddle_countsAsStrongDependence() {
        // Twenty days with, then twenty without: r = (40/39)·(37/40) = 37/39 for both series.
        let present = (0..<40).map { $0 < 20 }
        let inflation = CorrelationStats.varianceInflation(days(present, present.map { $0 ? 7 : 2 }), strataCount: 1)
        let r = 37.0 / 39.0
        #expect(abs(inflation - (1 + r * r) / (1 - r * r)) < 1e-9, "\(inflation)")
    }

    @Test func slowStretchesUnderDailyNoise_countMoreThanTheirNeighboursShow() {
        // Stretches of 15 days for both series, with single days out of line. The neighbouring days
        // alone would give 1.12.
        let runs = (0..<120).map { ($0 / 15) % 2 == 0 }
        let present = runs.indices.map { runs[$0] != ($0 % 5 == 3) }
        let values = runs.indices.map { (runs[$0] ? 6.0 : 3.0) + ($0 % 7 == 1 ? 2 : 0) }
        let inflation = CorrelationStats.varianceInflation(days(present, values), strataCount: 1)
        #expect(abs(inflation - 1.852291415) < 1e-6, "\(inflation)")
    }

    @Test func thePhaseFactor_isNotPersistentJustBecausePhasesLastSeveralDays() {
        // Four phases of seven days with levels of their own and nothing else: one stratum, four levels.
        let list = (0..<84).map { i in
            CorrelationStats.PairedDay(
                stratum: 0, level: (i / 7) % 4, dayNumber: i, isPresent: (i / 7) % 4 == 0,
                value: Double((i / 7) % 4) * 2 + Double(i % 2))
        }
        #expect(CorrelationStats.varianceInflation(list, strataCount: 4) == 1)
    }

    @Test func onlyOnePersistentSeries_changesNothing_andGapsAreNotNeighbours() {
        let runs = (0..<40).map { $0 < 20 }
        let alternating = (0..<40).map { $0 % 2 == 0 ? 5.0 : 3.0 }
        #expect(CorrelationStats.varianceInflation(days(runs, alternating), strataCount: 1) == 1)
        // Logged every second day only: no neighbouring days, nothing to estimate.
        #expect(CorrelationStats.varianceInflation(days(runs, runs.map { $0 ? 7 : 2 }, step: 2), strataCount: 1) == 1)
    }

    @Test func aLevelThatFollowsTheStratum_isNotPersistence() {
        // Two strata, one after the other, with different levels; inside each the days alternate.
        let list = (0..<40).map { i in
            CorrelationStats.PairedDay(stratum: i / 20, level: i / 20, dayNumber: i, isPresent: i % 2 == 0, value: (i < 20 ? 1 : 8) + Double(i % 2))
        }
        #expect(CorrelationStats.varianceInflation(list, strataCount: 2) == 1)
    }

    @Test func dependentRankP_isTheRankP_withoutInflation_andGrowsWithIt() throws {
        let stratum = CorrelationStats.RankStratum(
            present: (0..<20).map { Double(4 + $0 % 4) }, absent: (0..<20).map { Double(2 + $0 % 4) })
        let ranks = try #require(CorrelationStats.stratifiedRanks([stratum]))
        let plain = CorrelationStats.dependentRankP(ranks, inflation: 1)
        #expect(plain == CorrelationStats.mannWhitneyP(present: stratum.present, absent: stratum.absent))
        #expect(CorrelationStats.dependentRankP(ranks, inflation: 2) > plain)
        #expect(CorrelationStats.dependentRankP(ranks, inflation: 10) > CorrelationStats.dependentRankP(ranks, inflation: 2))
    }

    @Test func aFactorStretchFollowedByAStretchWithout_isNoFinding() {
        func cards(_ offset: (Int) -> Int) -> [Insight] {
            CorrelationEngine.insights(
                from: (0..<40).map { i in
                    Fixtures.snapshot(
                        offset: offset(i), symptoms: [SymptomPoint(type: .pelvicPain, severity: i < 20 ? 7 : 2)],
                        foodTags: [i < 20 ? .dairy : .caffeine])
                },
                asOf: Fixtures.day(0), calendar: Fixtures.calendar)
        }
        #expect(cards { -$0 }.isEmpty)
        #expect(cards(Fixtures.inTurns).contains { $0.signalKey == "correlation.food.dairy.symptom.pelvicPain" })
    }

    // MARK: Simulation

    enum Rhythm { case dayToDay(Double), weekend }

    /// A logger with eight factors and three symptoms. `dayToDay(r)`: every factor is the same as the day
    /// before with probability r, and the noise of every symptom has day-to-day correlation r. `weekend`:
    /// caffeine and alcohol are logged more on weekends and pelvic pain is 3 points higher then, whatever
    /// was logged. `effect` points are added to pelvic pain on caffeine days.
    static func simulated(days count: Int, rhythm: Rhythm, effect: Double, seed: UInt64) -> [DaySnapshot] {
        var rng = GoldenScenarios.Generator(state: seed)
        var rho = 0.0, followsWeek = false
        switch rhythm {
        case .dayToDay(let r): rho = r
        case .weekend: followsWeek = true
        }
        func normal() -> Double { (0..<12).reduce(0.0) { sum, _ in sum + rng.unit() } - 6 }
        func severity(_ level: Double, _ sd: Double, _ noise: Double) -> Int { min(10, max(0, Int((level + sd * noise).rounded()))) }
        var before = [Bool](repeating: false, count: 8), noiseBefore = [Double](repeating: 0, count: 3)
        return (0..<count).map { index in
            func logged(_ factor: Int, _ share: Double) -> Bool {
                let draw = rng.unit(), keep = rng.unit()
                if index == 0 || keep >= rho { before[factor] = draw < share }
                return before[factor]
            }
            func noise(_ symptom: Int) -> Double {
                let fresh = normal()
                noiseBefore[symptom] = index == 0 ? fresh : rho * noiseBefore[symptom] + (1 - rho * rho).squareRoot() * fresh
                return noiseBefore[symptom]
            }
            let offset = index - count + 1
            let weekday = Fixtures.calendar.component(.weekday, from: Fixtures.day(offset))
            let weekend = followsWeek && (weekday == 1 || weekday == 7)
            let caffeine = logged(0, followsWeek ? (weekend ? 0.85 : 0.35) : 0.5)
            var food: [FoodTag] = caffeine ? [.caffeine] : []
            if logged(1, 0.4) { food.append(.dairy) }
            if logged(2, followsWeek ? (weekend ? 0.7 : 0.1) : 0.2) { food.append(.alcohol) }
            if logged(3, 0.3) { food.append(.highSugar) }
            var symptoms = [
                SymptomPoint(type: .pelvicPain, severity: severity(4 + (caffeine ? effect : 0) + (weekend ? 3 : 0), 1.5, noise(0))),
                SymptomPoint(type: .fatigue, severity: severity(4, 2, noise(1))),
            ]
            let headache = severity(4, 1.5, noise(2))
            if logged(4, 0.4) { symptoms.append(SymptomPoint(type: .headache, severity: headache)) }
            let walked = logged(5, 0.4), sleptPoorly = logged(6, 0.3), stressed = logged(7, 0.36)
            let stress = stressed ? 7 + Int(rng.unit() * 4) : Int(rng.unit() * 7)
            return Fixtures.snapshot(
                offset: offset, symptoms: symptoms, foodTags: food, activityType: walked ? .walking : nil,
                sleepQuality: sleptPoorly ? .poor : .good, stress: stress, mood: 1 + Int(rng.unit() * 5))
        }
    }

    /// Shares of simulated loggers with an early pattern, with a finding, and with the caffeine and
    /// pelvic-pain pair shown either way.
    static func shares(days: Int, rhythm: Rhythm, effect: Double, loggers: Int = 100) -> (early: Double, firm: Double, pair: Double) {
        var early = 0, firm = 0, pair = 0
        for logger in 1...loggers {
            let cards = CorrelationEngine.insights(
                from: simulated(days: days, rhythm: rhythm, effect: effect, seed: UInt64(logger) * 104_729 + UInt64(days)),
                asOf: Fixtures.day(0), calendar: Fixtures.calendar)
            if cards.contains(where: { $0.signalKey.hasPrefix("emerging.") }) { early += 1 }
            if cards.contains(where: { !$0.signalKey.hasPrefix("emerging.") }) { firm += 1 }
            if cards.contains(where: { $0.signalKey.contains("food.caffeine") && $0.signalKey.contains("pelvicPain") }) { pair += 1 }
        }
        return (Double(early) / Double(loggers), Double(firm) / Double(loggers), Double(pair) / Double(loggers))
    }

    @Test(arguments: [30, 60])
    func whenDaysResembleTheDayBefore_chanceFindingsStayRare(days: Int) {
        let result = Self.shares(days: days, rhythm: .dayToDay(0.7), effect: 0)
        print("PERSIST-NULL days=\(days) early=\(result.early) firm=\(result.firm)")
        #expect(result.early <= 0.05 && result.firm <= 0.05)
    }

    @Test(arguments: [60, 120])
    func whenOnlyTheWeekendDiffers_chanceFindingsStayRare(days: Int) {
        let result = Self.shares(days: days, rhythm: .weekend, effect: 0)
        print("WEEKEND-NULL days=\(days) early=\(result.early) firm=\(result.firm)")
        #expect(result.early <= 0.10 && result.firm <= 0.10)
    }

    @Test func aRealDifference_isStillFound_withAWeekendHabitAndWithPersistentDays() {
        let weekend = Self.shares(days: 60, rhythm: .weekend, effect: 3)
        let persistent = Self.shares(days: 60, rhythm: .dayToDay(0.5), effect: 3)
        print("REAL days=60 weekend=\(weekend.pair) persistent=\(persistent.pair)")
        #expect(weekend.pair >= 0.80)
        #expect(persistent.pair >= 0.60)
    }
}
