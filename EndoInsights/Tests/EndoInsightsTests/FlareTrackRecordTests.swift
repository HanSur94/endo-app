// GitHub issue #23 — the early-warning card says what a harder stretch is (in the user's own numbers)
// and how often the same pattern was followed by one in their past year. A pattern that mostly was NOT
// followed by one is withheld.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#23 flare warning: definition and track record")
struct FlareTrackRecordTests {

    /// Deterministic generator (SplitMix64), so every simulated history is the same on every run.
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

    /// 400 days of pelvic pain around `base`. Every `period` days the level is `lift` higher for
    /// `length` days; the most recent such stretch began `lastStart` days before today.
    private func history(base: Double, lift: Double, length: Int, period: Int, lastStart: Int,
                         sd: Double, seed: UInt64 = 42) -> [DaySnapshot] {
        var rng = Generator(state: seed)
        return (0..<400).map { index in
            let age = 399 - index
            var inStretch = false
            var start = lastStart
            while start - length < 400 {
                if age <= start && age > start - length { inStretch = true }
                start += period
            }
            let level = inStretch ? base + lift : base
            let severity = min(10, max(0, Int((level + sd * rng.normal()).rounded())))
            return Fixtures.snapshot(offset: -age, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
        }
    }

    private func warning(_ snapshots: [DaySnapshot], asOf offset: Int = 0) -> Insight? {
        let upTo = Fixtures.day(offset)
        return FlareEngine.flareWarning(from: snapshots.filter { $0.day <= upTo }, asOf: upTo, calendar: Fixtures.calendar)
            .first { $0.kind == .flare && !$0.isInsufficiencyNotice }
    }

    /// The first day in the last `days` on which the card shows, with the track record on that day.
    private func firstWarning(_ snapshots: [DaySnapshot], lastDays days: Int) -> (offset: Int, insight: Insight, record: FlareEngine.TrackRecord)? {
        for offset in (-days + 1)...0 {
            if let insight = warning(snapshots, asOf: offset) {
                let upTo = Fixtures.day(offset)
                let record = FlareEngine.trackRecord(snapshots.filter { $0.day <= upTo }, today0: upTo, calendar: Fixtures.calendar)
                return (offset, insight, record)
            }
        }
        return nil
    }

    // MARK: - The personal level

    @Test func hardDayThreshold_isTheLevelFourOfFiveReadingsStayAtOrBelow() {
        // 20 readings: sixteen 3s and four 7s → the 16th smallest (nearest rank for 80%) is 3.
        let snaps = (0..<20).map { Fixtures.snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: $0 < 4 ? 7 : 3)]) }
        #expect(FlareEngine.hardDayThreshold(type: .pelvicPain, snapshots: snaps, upTo: Fixtures.day(0), calendar: Fixtures.calendar) == 3)
    }

    @Test func hardDayThreshold_needsEnoughReadings_andReadsNothingAfterTheDay() {
        let few = (0..<13).map { Fixtures.snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 4)]) }
        #expect(FlareEngine.hardDayThreshold(type: .pelvicPain, snapshots: few, upTo: Fixtures.day(0), calendar: Fixtures.calendar) == nil)

        // Twenty readings of 2 up to day -10, then ten readings of 9 after it: judged on day -10, only the 2s count.
        let past = (10..<30).map { Fixtures.snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 2)]) }
        let later = (0..<10).map { Fixtures.snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 9)]) }
        #expect(FlareEngine.hardDayThreshold(type: .pelvicPain, snapshots: past + later, upTo: Fixtures.day(-10), calendar: Fixtures.calendar) == 2)
    }

    // MARK: - Track record

    @Test func recurringLongStretches_showTheCardWithItsRecord() throws {
        // Ten harder days every 60 days: when the pattern shows, most of the following week is hard.
        let snaps = history(base: 3, lift: 4, length: 10, period: 60, lastStart: 6, sd: 0.8)
        let found = try #require(firstWarning(snaps, lastDays: 7), "A 4-point rise that began 6 days ago should show the card.")
        print("TRACK long stretches: day \(found.offset) record \(found.record) — \(found.insight.detail)")
        #expect(found.record.signals >= 3)
        #expect(Double(found.record.held) / Double(found.record.signals) >= 0.5)
        #expect(found.insight.detail.contains("\(found.record.held) of the \(found.record.signals) earlier occasions"))
        #expect(found.insight.detail.contains("a harder stretch here means two or more days within a week above"))
    }

    @Test func recurringShortBursts_thatDoNotContinue_areWithheld() {
        // Five much higher days every 60 days. By the time the weekly average has risen enough for the
        // pattern to show, the burst is nearly over, so a harder stretch rarely follows.
        let snaps = history(base: 3, lift: 5, length: 5, period: 60, lastStart: 6, sd: 0.5)
        var patternDays = 0
        for offset in -6...0 {
            let upTo = Fixtures.day(offset)
            let visible = snaps.filter { $0.day <= upTo }
            guard FlareEngine.risingSeveritySignal(visible, today0: upTo, calendar: Fixtures.calendar) != nil else { continue }
            patternDays += 1
            let record = FlareEngine.trackRecord(visible, today0: upTo, calendar: Fixtures.calendar)
            print("TRACK short bursts: day \(offset) record \(record)")
            #expect(record.signals >= FlareEngine.minScoredSignals)
            #expect(Double(record.held) / Double(record.signals) < FlareEngine.minHeldShare)
            #expect(warning(snaps, asOf: offset) == nil, "A pattern that was mostly not followed by a harder stretch must be withheld.")
        }
        #expect(patternDays > 0, "The rising pattern itself should show on at least one of the last 7 days.")
    }

    @Test func firstOccurrence_isShown_andSaysThereIsNoRecordYet() throws {
        // Very steady for 390 days (so nothing showed by chance), then a sustained 4-point rise that
        // began 6 days ago.
        var rng = Generator(state: 7)
        let snaps: [DaySnapshot] = (0..<400).map { index in
            let age = 399 - index
            let level = age <= 6 ? 7.0 : 3.0
            let severity = min(10, max(0, Int((level + 0.3 * rng.normal()).rounded())))
            return Fixtures.snapshot(offset: -age, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
        }
        let found = try #require(firstWarning(snaps, lastDays: 7))
        #expect(found.record == FlareEngine.TrackRecord(signals: 0, held: 0))
        #expect(found.insight.detail.contains("no record yet"))
    }

    @Test func oneStretch_isOneOccurrence_andNeedsAFullWeekAfterIt() {
        let snaps = history(base: 3, lift: 4, length: 10, period: 60, lastStart: 6, sd: 0.3)
        let record = FlareEngine.trackRecord(snaps, today0: Fixtures.day(0), calendar: Fixtures.calendar)
        // Stretches began 6, 66, 126, 186, 246, 306 and 366 days ago. The one in progress has no full week
        // after it; the other six each count once, although the pattern shows on several days of each.
        #expect(record == FlareEngine.TrackRecord(signals: 6, held: 6))
    }

    /// What the gate costs: a steady year (where the pattern can show by chance) followed by a real,
    /// sustained 3-point rise. Returns the share of simulated people who see the card within 10 days.
    @Test func aRealRiseAfterASteadyYear_isStillMostlyShown() {
        let seeds = (1...20).map { UInt64($0) * 104_729 }
        var shown = 0
        var withheldByRecord = 0
        for seed in seeds {
            var rng = Generator(state: seed)
            let snaps: [DaySnapshot] = (0..<400).map { index in
                let age = 399 - index
                let level = age < 10 ? 7.0 : 4.0
                let severity = min(10, max(0, Int((level + 1.5 * rng.normal()).rounded())))
                return Fixtures.snapshot(offset: -age, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
            }
            if firstWarning(snaps, lastDays: 10) != nil {
                shown += 1
            } else {
                let record = FlareEngine.trackRecord(snaps, today0: Fixtures.day(0), calendar: Fixtures.calendar)
                if record.signals >= FlareEngine.minScoredSignals { withheldByRecord += 1 }
            }
        }
        let share = Double(shown) / Double(seeds.count)
        print("TRACK real rise after a steady year: shown \(shown) of \(seeds.count), withheld by record \(withheldByRecord)")
        #expect(share >= 0.8, "A sustained 3-point rise should still show for most people; got \(share).")
    }

    /// A history with small rises that were not followed by a harder stretch (five days at +3 every 60
    /// days), then a far larger sustained rise. The small ones must not swallow the large one — and a
    /// further small one stays withheld.
    @Test func aRiseLargerThanEveryEarlierMiss_isShownDespiteAPoorRecord() {
        func snaps(finalLift: Double, finalLength: Int) -> [DaySnapshot] {
            var rng = Generator(state: 42)
            return (0..<400).map { index in
                let age = 399 - index
                var level = 3.0
                var start = 45
                while start - 5 < 400 {
                    if age <= start && age > start - 5 { level = 6.0 }
                    start += 60
                }
                if age < finalLength { level = 3.0 + finalLift }
                let severity = min(10, max(0, Int((level + 0.5 * rng.normal()).rounded())))
                return Fixtures.snapshot(offset: -age, symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)])
            }
        }
        let large = snaps(finalLift: 6, finalLength: 7)
        let record = FlareEngine.trackRecord(large, today0: Fixtures.day(0), calendar: Fixtures.calendar)
        #expect(record.signals >= FlareEngine.minScoredSignals)
        #expect(Double(record.held) / Double(record.signals) < FlareEngine.minHeldShare, "The record is poor: \(record)")
        let largestMiss = try! #require(record.largestMissedRise)
        let rising = try! #require(FlareEngine.risingSeveritySignal(large, today0: Fixtures.day(0), calendar: Fixtures.calendar))
        print("TRACK larger-than-misses: record \(record.held)/\(record.signals), largest miss \(largestMiss), now \(rising.rise)")
        #expect(rising.rise > largestMiss + TrendsEngine.directionBand)

        let insight = warning(large)
        #expect(insight != nil, "A rise far above every earlier miss is shown.")
        #expect(insight?.detail.contains(FlareCopyText.largerThanMisses) == true)
        #expect(insight?.detail.contains(FlareCopyText.trackRecord(signals: record.signals, held: record.held)) == true,
                "The poor record is still stated.")

        // One more rise of the usual small size: still withheld.
        let small = snaps(finalLift: 3, finalLength: 5)
        #expect((-6...0).allSatisfy { warning(small, asOf: $0) == nil }, "A rise no larger than the earlier misses stays withheld.")
    }

    // MARK: - Copy

    @Test(arguments: [InsightLanguage.en, .de])
    func copy_passesTheClaimsPolicy(language: InsightLanguage) {
        InsightLanguage.$override.withValue(language) {
            let sentences = [FlareCopyText.definition(symptom: TrendsEngine.displayName(.pelvicPain), above: 6)]
                + [(0, 0), (1, 1), (1, 0), (5, 3)].map { FlareCopyText.trackRecord(signals: $0.0, held: $0.1) }
                + [FlareCopyText.largerThanMisses]
            for sentence in sentences {
                let violation = language == .de ? GermanForbiddenTerms.violation(in: sentence) : ForbiddenTerms.violation(in: sentence)
                #expect(violation == nil, "\(language): '\(violation ?? "")' in: \(sentence)")
            }
        }
    }
}
