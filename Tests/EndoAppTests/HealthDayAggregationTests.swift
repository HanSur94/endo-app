// Issue #40 — the pure part of the Health import: merging intervals, assigning a night to the day it
// ends on, and reducing a day's samples to one value per domain. Synthetic samples only.
import Testing
import Foundation
@testable import EndoApp

@Suite("Health import: interval merge, night assignment, one value per day")
struct HealthDayAggregationTests {

    static let berlin = DayKey.gregorian(in: TimeZone(identifier: "Europe/Berlin")!)

    /// `hours` o'clock (wall clock, fractions allowed) on the day `key` in Berlin; negative hours are
    /// the evening before, 24 and more the next day.
    static func t(_ key: String, _ hours: Double) -> Date {
        let dayOffset = Int((hours / 24).rounded(.down))
        let rest = hours - Double(dayOffset) * 24
        let day = DayKey.date(for: DayKey.key(key, addingDays: dayOffset)!, calendar: berlin)!
        let hour = Int(rest.rounded(.down))
        let minute = Int(((rest - Double(hour)) * 60).rounded())
        return berlin.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    static func asleep(_ key: String, _ from: Double, _ to: Double) -> HealthSample {
        HealthSample(start: t(key, from), end: t(key, to), kind: .asleep)
    }

    private func sleep(_ samples: [HealthSample]) -> [String: Double] {
        var result: [String: Double] = [:]
        for day in HealthDayAggregation.sleepDays(samples, calendar: Self.berlin) {
            if case let .sleep(hours) = day.payload { result[day.dayKey] = hours }
        }
        return result
    }

    // MARK: - Interval merge

    @Test func overlappingAndTouchingIntervalsMerge() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func interval(_ a: Double, _ b: Double) -> (start: Date, end: Date) {
            (base.addingTimeInterval(a * 3600), base.addingTimeInterval(b * 3600))
        }
        let merged = HealthDayAggregation.mergedIntervals([
            interval(5, 6), interval(0, 2), interval(1, 3), interval(3, 4), interval(8, 8), interval(10, 9), interval(5.5, 5.75),
        ])
        #expect(merged.count == 2)
        #expect(merged[0].start == base && merged[0].end == base.addingTimeInterval(4 * 3600))
        #expect(merged[1].start == base.addingTimeInterval(5 * 3600) && merged[1].end == base.addingTimeInterval(6 * 3600))
        #expect(HealthDayAggregation.mergedIntervals([]).isEmpty)
    }

    // MARK: - Sleep

    @Test func aNightCountsForTheDayItEndsOn() {
        // 23:00 on the 9th to 07:00 on the 10th: eight hours, all for the 10th.
        #expect(sleep([Self.asleep("2026-03-10", -1, 7)]) == ["2026-03-10": 8])
        // Going to bed after midnight gives the same day.
        #expect(sleep([Self.asleep("2026-03-10", 0.5, 7.5)]) == ["2026-03-10": 7])
    }

    @Test func manySegmentsOfOneNightAddUp() {
        // A watch reports a night as stages with short waking gaps in between.
        let night = [
            Self.asleep("2026-03-10", -1, 0.5), Self.asleep("2026-03-10", 0.5, 2),
            Self.asleep("2026-03-10", 2.25, 4), Self.asleep("2026-03-10", 4, 6.75),
        ]
        #expect(sleep(night) == ["2026-03-10": 7.5])
    }

    @Test func twoSourcesReportingTheSameNightAreNotAddedUp() {
        let watch = [Self.asleep("2026-03-10", -1, 3), Self.asleep("2026-03-10", 3.5, 7)]
        let phone = [Self.asleep("2026-03-10", -0.5, 6.5)]
        // Union of 23:00–07:00 minus nothing (the phone covers the watch's gap): 8 h, not 14.
        #expect(sleep(watch + phone) == ["2026-03-10": 8])
        // The same sample delivered twice counts once.
        #expect(sleep(watch + watch) == ["2026-03-10": 7.5])
    }

    @Test func anAfternoonNapCountsForItsOwnDayAndTheEveningForTheNext() {
        let samples = [
            Self.asleep("2026-03-10", -1, 6),        // the night into the 10th: 7 h
            Self.asleep("2026-03-10", 14, 15),       // a nap on the 10th: 1 h
            Self.asleep("2026-03-10", 22, 30),       // 22:00 on the 10th to 06:00 on the 11th: 8 h
        ]
        #expect(sleep(samples) == ["2026-03-10": 8, "2026-03-11": 8])
    }

    @Test func anIntervalAcrossTheEveningBoundaryIsSplitThere() {
        // 17:00–19:00: one hour before the 18:00 boundary, one hour after.
        #expect(sleep([Self.asleep("2026-03-10", 17, 19)]) == ["2026-03-10": 1, "2026-03-11": 1])
        #expect(HealthDayAggregation.sleepDayKey(for: Self.t("2026-03-10", 17.99), calendar: Self.berlin) == "2026-03-10")
        #expect(HealthDayAggregation.sleepDayKey(for: Self.t("2026-03-10", 18), calendar: Self.berlin) == "2026-03-11")
    }

    @Test func nightsAcrossTheClockChangesHaveTheirRealLength() {
        // 29 March 2026: 02:00 becomes 03:00. 23:00–07:00 by the clock is seven real hours.
        let spring = HealthSample(start: Self.t("2026-03-28", 23), end: Self.t("2026-03-29", 7), kind: .asleep)
        #expect(sleep([spring]) == ["2026-03-29": 7])
        // 25 October 2026: 03:00 becomes 02:00. The same clock times are nine real hours.
        let autumn = HealthSample(start: Self.t("2026-10-24", 23), end: Self.t("2026-10-25", 7), kind: .asleep)
        #expect(sleep([autumn]) == ["2026-10-25": 9])
    }

    @Test func theNightBelongsToTheWakeUpDayOfTheZoneTheUserIsIn() {
        let losAngeles = DayKey.gregorian(in: TimeZone(identifier: "America/Los_Angeles")!)
        let night = Self.asleep("2026-03-10", -1, 7)   // 23:00–07:00 in Berlin = 15:00–23:00 the day before in LA
        let days = HealthDayAggregation.sleepDays([night], calendar: losAngeles)
        // Read in Los Angeles the same eight hours straddle the 18:00 boundary there.
        #expect(days.map(\.dayKey) == ["2026-03-09", "2026-03-10"])
        #expect(days.map(\.payload) == [.sleep(hours: 3), .sleep(hours: 5)])
    }

    @Test func noAsleepTimeIsNoDayAtAll() {
        #expect(sleep([]).isEmpty)
        #expect(sleep([HealthSample(start: Self.t("2026-03-10", 3), end: Self.t("2026-03-10", 3), kind: .asleep)]).isEmpty)
    }

    // MARK: - Workouts

    @Test func workoutsOfADaySumWithoutDoubleCountingAndKeepTheLongestType() {
        let samples = [
            HealthSample(start: Self.t("2026-03-10", 8), end: Self.t("2026-03-10", 8 + 20.0 / 60), kind: .workout(.walking)),
            HealthSample(start: Self.t("2026-03-10", 18), end: Self.t("2026-03-10", 18.75), kind: .workout(.strength)),
            // The phone recorded the same strength session, a little shorter.
            HealthSample(start: Self.t("2026-03-10", 18), end: Self.t("2026-03-10", 18.5), kind: .workout(.strength)),
            HealthSample(start: Self.t("2026-03-11", 7), end: Self.t("2026-03-11", 7.5), kind: .workout(.cardio)),
        ]
        let days = HealthDayAggregation.workoutDays(samples, calendar: Self.berlin)
        #expect(days == [
            ImportedDayValue(dayKey: "2026-03-10", domain: .workouts, payload: .workout(type: .strength, minutes: 65)),
            ImportedDayValue(dayKey: "2026-03-11", domain: .workouts, payload: .workout(type: .cardio, minutes: 30)),
        ])
        // The result does not depend on the order the samples arrive in.
        #expect(HealthDayAggregation.workoutDays(samples.reversed(), calendar: Self.berlin) == days)
    }

    // MARK: - Cycle and nutrition

    @Test func theHeaviestFlowOfTheDayIsKept() {
        let samples = [
            HealthSample(start: Self.t("2026-03-10", 8), end: Self.t("2026-03-10", 8), kind: .flow(.light)),
            HealthSample(start: Self.t("2026-03-10", 20), end: Self.t("2026-03-10", 20), kind: .flow(.heavy)),
            HealthSample(start: Self.t("2026-03-10", 22), end: Self.t("2026-03-10", 22), kind: .flow(.medium)),
            HealthSample(start: Self.t("2026-03-11", 9), end: Self.t("2026-03-11", 9), kind: .flow(.spotting)),
        ]
        #expect(HealthDayAggregation.cycleDays(samples, calendar: Self.berlin) == [
            ImportedDayValue(dayKey: "2026-03-10", domain: .cycle, payload: .cycle(flowRaw: FlowIntensity.heavy.rawValue)),
            ImportedDayValue(dayKey: "2026-03-11", domain: .cycle, payload: .cycle(flowRaw: FlowIntensity.spotting.rawValue)),
        ])
    }

    @Test func nutritionIsPresenceOnlyOncePerDay() {
        let samples = [
            HealthSample(start: Self.t("2026-03-10", 8), end: Self.t("2026-03-10", 8), kind: .dietaryEnergy),
            HealthSample(start: Self.t("2026-03-10", 13), end: Self.t("2026-03-10", 13), kind: .dietaryEnergy),
        ]
        #expect(HealthDayAggregation.nutritionDays(samples, calendar: Self.berlin)
                == [ImportedDayValue(dayKey: "2026-03-10", domain: .nutrition, payload: .nutrition(ateThatDay: true))])
    }

    @Test func eachDomainOnlyReadsItsOwnSamples() {
        let mixed = [
            Self.asleep("2026-03-10", 0, 7),
            HealthSample(start: Self.t("2026-03-10", 8), end: Self.t("2026-03-10", 9), kind: .workout(.cardio)),
            HealthSample(start: Self.t("2026-03-10", 8), end: Self.t("2026-03-10", 8), kind: .flow(.light)),
        ]
        #expect(HealthDayAggregation.days(.nutrition, from: mixed, calendar: Self.berlin).isEmpty)
        #expect(HealthDayAggregation.days(.sleep, from: mixed, calendar: Self.berlin).count == 1)
        #expect(HealthDayAggregation.days(.workouts, from: mixed, calendar: Self.berlin).count == 1)
        #expect(HealthDayAggregation.days(.cycle, from: mixed, calendar: Self.berlin).count == 1)
    }
}
