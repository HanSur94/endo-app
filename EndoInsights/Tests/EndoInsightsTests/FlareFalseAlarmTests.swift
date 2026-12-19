// GitHub issue #23 — how often does the early-warning card appear for someone whose symptoms are NOT
// changing? A steady logger with ordinary day-to-day variation is simulated for a year; any warning in
// that year is a false alarm, because nothing is rising.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#23 flare warning false-alarm rate on steady data")
struct FlareFalseAlarmTests {

    /// Deterministic generator (SplitMix64), so the simulated year is the same on every run.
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
        /// Roughly normal noise (sum of 12 uniforms), mean 0, standard deviation 1.
        mutating func normal() -> Double { (0..<12).reduce(0.0) { sum, _ in sum + unit() } - 6 }
    }

    /// `days` consecutive days of one symptom around `level` with day-to-day noise `sd`; a day is logged
    /// with probability `logRate`.
    private func steadyHistory(days: Int, level: Double, sd: Double, logRate: Double, seed: UInt64) -> [DaySnapshot] {
        var rng = Generator(state: seed)
        return (0..<days).compactMap { offset in
            let severity = min(10, max(0, Int((level + sd * rng.normal()).rounded())))
            guard rng.unit() < logRate else { return nil }
            return Fixtures.snapshot(offset: offset - days + 1, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
        }
    }

    /// Share of weeks, over the last 52, in which a warning showed on at least one day.
    private func falseAlarmWeekShare(level: Double, sd: Double, logRate: Double, seed: UInt64) -> Double {
        let total = 60 + 364
        let history = steadyHistory(days: total, level: level, sd: sd, logRate: logRate, seed: seed)
        var weeksWithWarning = 0
        for week in 0..<52 {
            var warned = false
            for dayInWeek in 0..<7 {
                let offset = -(week * 7 + dayInWeek)
                let upTo = Fixtures.day(offset)
                let visible = history.filter { $0.day <= upTo }
                let out = FlareEngine.flareWarning(from: visible, asOf: upTo, calendar: Fixtures.calendar)
                if out.contains(where: { $0.kind == .flare && !$0.isInsufficiencyNotice }) { warned = true; break }
            }
            if warned { weeksWithWarning += 1 }
        }
        return Double(weeksWithWarning) / 52
    }

    @Test(arguments: [(5.0, 1.5, 1.0), (4.0, 2.0, 1.0), (6.0, 1.0, 0.85), (3.0, 2.5, 0.9)])
    func steadyLogger_rarelySeesAWarning(level: Double, sd: Double, logRate: Double) {
        let shares = (1...4).map { falseAlarmWeekShare(level: level, sd: sd, logRate: logRate, seed: UInt64($0) * 7919) }
        let mean = shares.reduce(0, +) / Double(shares.count)
        print("FALSE-ALARM level=\(level) sd=\(sd) log=\(logRate) weeks=\(shares) mean=\(mean)")
        #expect(mean <= 0.06, "A steady logger should see a warning in about 1 week in 20 at most; got \(mean).")
    }

    /// A real change: after a steady stretch the level steps up by `step` points and stays there.
    /// Returns the share of seeds in which a warning shows within the first 10 days of the higher level.
    private func detectionShare(step: Double, sd: Double) -> Double {
        let seeds = (1...20).map { UInt64($0) * 104_729 }
        var detected = 0
        for seed in seeds {
            var rng = Generator(state: seed)
            let total = 120
            let history: [DaySnapshot] = (0..<total).map { index in
                let offset = index - total + 1
                let level = offset > -10 ? 4.0 + step : 4.0
                let severity = min(10, max(0, Int((level + sd * rng.normal()).rounded())))
                return Fixtures.snapshot(offset: offset, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
            }
            let seen = (-9...0).contains { offset in
                let upTo = Fixtures.day(offset)
                return FlareEngine.flareWarning(from: history.filter { $0.day <= upTo }, asOf: upTo, calendar: Fixtures.calendar)
                    .contains { $0.kind == .flare && !$0.isInsufficiencyNotice }
            }
            if seen { detected += 1 }
        }
        return Double(detected) / Double(seeds.count)
    }

    @Test func aSustainedRise_isStillNoticed() {
        let clear = detectionShare(step: 3, sd: 1.5)
        let moderate = detectionShare(step: 2, sd: 1.5)
        print("DETECTION step3=\(clear) step2=\(moderate)")
        #expect(clear >= 0.9, "A 3-point sustained rise should be noticed within 10 days in most cases; got \(clear).")
        #expect(moderate >= 0.6, "A 2-point sustained rise should be noticed in most cases; got \(moderate).")
    }

    @Test func oneOrTwoReadingsInAWeek_neverMakeAWarning() {
        // 60 steady days, then a week with only two (high) readings.
        var history = (-70 ... -8).map { Fixtures.snapshot(offset: $0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]) }
        history += [-3, 0].map { Fixtures.snapshot(offset: $0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 9)]) }
        #expect(FlareEngine.flareWarning(from: history, asOf: Fixtures.day(0), calendar: Fixtures.calendar)
            .allSatisfy { $0.kind != .flare || $0.isInsufficiencyNotice })
    }
}
