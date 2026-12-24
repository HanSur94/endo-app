// EndoInsights — the generator of the shared golden INPUTS (GitHub issue #54).
//
// Synthetic demo data only. Every scenario is built from a seeded SplitMix64 sequence, so the same
// code always writes the same `<name>.input.json`. `GoldenVectorTests.inputsMatchTheGenerator` fails
// when a committed input file and this generator disagree; `ENDO_WRITE_GOLDEN=1 swift test --filter Golden`
// rewrites the inputs and the expected outputs.
import Foundation
@testable import EndoInsights

enum GoldenScenarios {

    /// Deterministic generator (SplitMix64).
    struct Generator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        /// Uniform in [0, 1).
        mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992.0 }
        mutating func chance(_ p: Double) -> Bool { unit() < p }
        /// Uniform whole number in `lower...upper`.
        mutating func int(_ lower: Int, _ upper: Int) -> Int { lower + Int(next() % UInt64(upper - lower + 1)) }
    }

    static let medicationA = UUID(uuidString: "0A0A0A0A-0000-4000-8000-00000000000A")!
    static let medicationB = UUID(uuidString: "0B0B0B0B-0000-4000-8000-00000000000B")!

    static func clamp(_ value: Int, _ lower: Int, _ upper: Int) -> Int { min(upper, max(lower, value)) }

    static var all: [GoldenScenario] {
        [naturalCycleRich, firstThreeWeeks, allDaysSuppressedFlag, risingWeek, nextDayFood, medicationRegionsSleep,
         suppressionPeriodInHistory, suppressedNowAfterNaturalCycles,
         loggedMoreOftenAndTwoDaysLater, recurringHarderStretches, earlyFoodPattern, loggedAgainAfterAGap,
         weekendsAndSlowChanges, clotsSinceSuppressionEnded]
    }

    // MARK: - A: a rich, regular-cycle history

    /// Day offsets (from the anchor) of period starts for cycles of the given lengths.
    static func periodStarts(first: Int, lengths: [Int]) -> [Int] {
        var starts = [first]
        for length in lengths { starts.append(starts[starts.count - 1] + length) }
        return starts
    }

    static var naturalCycleRich: GoldenScenario {
        var rng = Generator(state: 101)
        let starts = periodStarts(first: 3, lengths: [28, 27, 29, 28, 30, 28, 28])
        var days: [DaySnapshot] = []
        for offset in 0..<200 {
            let skip = rng.chance(0.08)
            let cycleDay = starts.last(where: { $0 <= offset }).map { offset - $0 }
            let nextStart = starts.first(where: { $0 > offset })
            let menstrual = cycleDay.map { $0 < 5 } ?? false
            let luteal = nextStart.map { $0 - offset <= 11 } ?? false

            let logsFood = rng.chance(0.8)
            var food: [FoodTag] = []
            if logsFood {
                if rng.chance(0.4) { food.append(.dairy) }
                if rng.chance(0.55) { food.append(.caffeine) }
                if rng.chance(0.15) { food.append(.alcohol) }
                if rng.chance(0.2) { food.append(.highSugar) }
                if food.isEmpty { food.append(.other) }
            }
            let sleepHours = Double(rng.int(10, 18)) / 2.0          // 5.0 ... 9.0 in half hours
            let logsSleep = rng.chance(0.85)
            let poorSleep = sleepHours < 6.5 ? rng.chance(0.8) : rng.chance(0.1)
            let stress = rng.int(1, 9)
            let mood = clamp(4 - stress / 4 + rng.int(-1, 1), 1, 5)
            let activity: ActivityType? = rng.chance(0.4) ? [.walking, .yogaStretching, .running][rng.int(0, 2)] : nil
            let minutes = Double(rng.int(2, 9) * 10)

            var symptoms: [SymptomPoint] = []
            let pelvic = clamp(3 + (luteal ? 2 : 0) + (menstrual ? 3 : 0) + (food.contains(.dairy) ? 2 : 0) + rng.int(-1, 1), 0, 10)
            if rng.chance(0.85) { symptoms.append(SymptomPoint(type: .pelvicPain, severity: pelvic)) }
            if menstrual { symptoms.append(SymptomPoint(type: .dysmenorrhea, severity: rng.int(5, 8))) }
            if rng.chance(0.6) {
                symptoms.append(SymptomPoint(type: .fatigue, severity: clamp(3 + (poorSleep && logsSleep ? 3 : 0) + rng.int(-1, 1), 0, 10)))
            }
            if rng.chance(0.25) { symptoms.append(SymptomPoint(type: .headache, severity: rng.chance(0.2) ? nil : rng.int(2, 6))) }

            var pain: [PainPoint] = []
            if pelvic >= 5 { pain.append(PainPoint(region: .lowerAbdomenPelvis, severity: pelvic)) }
            if rng.chance(0.3) { pain.append(PainPoint(region: .lowerBack, severity: rng.int(2, 6))) }
            if rng.chance(0.15) { pain.append(PainPoint(region: .lowerQuadrantLeft, severity: nil)) }

            let flow: FlowIntensity? = cycleDay.flatMap { d in
                switch d {
                case 0, 1: return .heavy
                case 2: return .medium
                case 3, 4: return .light
                case 5: return rng.chance(0.4) ? .spotting : nil
                default: return nil
                }
            }
            let note = rng.chance(0.1)
            let tookA = offset >= 100 && rng.chance(0.9)
            if skip { continue }
            days.append(Fixtures.snapshot(
                offset: offset, symptoms: symptoms, pain: pain, flow: flow, clots: flow == .heavy && offset % 2 == 0,
                foodTags: food, activityType: activity, activityMinutes: activity == nil ? nil : minutes,
                activityIntensity: activity == nil ? nil : (minutes >= 60 ? .high : .medium),
                sleepHours: logsSleep ? sleepHours : nil, sleepQuality: logsSleep ? (poorSleep ? .poor : .good) : nil,
                medicationsTaken: tookA ? [medicationA] : [], tookPRN: pelvic >= 7,
                stress: stress, mood: mood, hasNote: note))
        }
        return GoldenScenario(
            name: "natural-cycle-rich",
            description: "200 days, regular cycles of 27 to 30 days, pelvic pain higher in the luteal and menstrual days and on dairy days, fatigue higher after poor sleep, one medication logged from day 100.",
            today: Fixtures.day(199), days: days)
    }

    // MARK: - B: the first weeks

    static var firstThreeWeeks: GoldenScenario {
        var rng = Generator(state: 202)
        var days: [DaySnapshot] = []
        for offset in 0..<18 where !rng.chance(0.2) {
            var symptoms = [SymptomPoint(type: .pelvicPain, severity: rng.int(2, 7))]
            if rng.chance(0.4) { symptoms.append(SymptomPoint(type: .fatigue, severity: rng.int(2, 6))) }
            days.append(Fixtures.snapshot(
                offset: offset, symptoms: symptoms,
                foodTags: rng.chance(0.5) ? [.caffeine] : [],
                sleepQuality: rng.chance(0.6) ? (rng.chance(0.3) ? .poor : .good) : nil,
                stress: rng.chance(0.7) ? rng.int(2, 8) : nil,
                mood: rng.chance(0.7) ? rng.int(1, 5) : nil))
        }
        return GoldenScenario(
            name: "first-three-weeks",
            description: "18 days of sparse logging: too little for any tested finding, enough for the early overview cards.",
            today: Fixtures.day(17), days: days)
    }

    // MARK: - C: the single suppression flag stamped on every day (how the apps call the engine today)

    static var allDaysSuppressedFlag: GoldenScenario {
        var rng = Generator(state: 303)
        var days: [DaySnapshot] = []
        for offset in 0..<120 {
            let caffeine = rng.chance(0.45)
            let logsFood = caffeine || rng.chance(0.6)
            let headache = clamp(2 + (caffeine ? 4 : 0) + rng.int(-1, 1), 0, 10)
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .headache, severity: headache),
                           SymptomPoint(type: .pelvicPain, severity: rng.int(2, 5))],
                // Breakthrough bleeding under suppression: must never become a cycle.
                flow: offset % 23 < 2 ? .light : nil,
                foodTags: logsFood ? (caffeine ? [.caffeine] : [.other]) : [],
                stress: rng.int(1, 8), suppressed: true))
        }
        return GoldenScenario(
            name: "all-days-suppressed-flag",
            description: "120 days, every day carries the suppressed flag (the single global flag the apps stamp today), some breakthrough bleeding, headache clearly higher on caffeine days.",
            today: Fixtures.day(119), days: days)
    }

    // MARK: - D: a steady history, then a clearly higher week

    static var risingWeek: GoldenScenario {
        var rng = Generator(state: 404)
        let starts = periodStarts(first: 2, lengths: [28, 28, 29, 28, 28])
        var days: [DaySnapshot] = []
        for offset in 0..<160 {
            let cycleDay = starts.last(where: { $0 <= offset }).map { offset - $0 }
            let recent = offset >= 153
            let severity = clamp((recent ? 8 : 4) + rng.int(-1, 1), 0, 10)
            let poorSleep = rng.chance(recent ? 0.7 : 0.2)
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)],
                flow: (cycleDay ?? 99) < 4 ? .medium : nil,
                sleepQuality: poorSleep ? .poor : .good,
                stress: rng.int(2, 6)))
        }
        return GoldenScenario(
            name: "rising-week",
            description: "160 days of steady pelvic pain around 4, regular cycles, and a last week around 8.",
            today: Fixtures.day(159), days: days)
    }

    // MARK: - E: a factor today, a symptom tomorrow

    static var nextDayFood: GoldenScenario {
        var rng = Generator(state: 505)
        var days: [DaySnapshot] = []
        var alcoholYesterday = false
        for offset in 0..<150 {
            let alcohol = rng.chance(0.25)
            let headache = clamp(2 + (alcoholYesterday ? 4 : 0) + rng.int(-1, 1), 0, 10)
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .headache, severity: headache)],
                foodTags: alcohol ? [.alcohol, .other] : [.other],
                stress: rng.int(2, 7)))
            alcoholYesterday = alcohol
        }
        return GoldenScenario(
            name: "next-day-food",
            description: "150 days, food logged every day, headache about 4 points higher the day AFTER alcohol and unchanged on the day itself.",
            today: Fixtures.day(149), days: days)
    }

    // MARK: - F: medications, pain regions, sleep hours, activity minutes

    static var medicationRegionsSleep: GoldenScenario {
        var rng = Generator(state: 606)
        var days: [DaySnapshot] = []
        for offset in 0..<140 {
            let afterA = offset >= 60
            let sleepHours = Double(rng.int(9, 19)) / 2.0           // 4.5 ... 9.5
            let activityMinutes: Double? = rng.chance(0.55) ? Double(rng.int(1, 10) * 10) : nil
            let pelvic = clamp((afterA ? 4 : 6) + rng.int(-1, 1), 0, 10)
            let fatigue = clamp((sleepHours < 6 ? 7 : (sleepHours <= 8 ? 4 : 3)) + rng.int(-1, 1), 0, 10)
            var pain: [PainPoint] = []
            if rng.chance(0.45) { pain.append(PainPoint(region: .lowerQuadrantLeft, severity: rng.int(3, 7))) }
            if rng.chance(0.2) { pain.append(PainPoint(region: .lowerBack, severity: rng.int(2, 5))) }
            if rng.chance(0.05) { pain.append(PainPoint(region: .head, severity: nil)) }
            var meds: [UUID] = []
            if afterA && rng.chance(0.9) { meds.append(medicationA) }
            if offset >= 125 { meds.append(medicationB) }
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: pelvic), SymptomPoint(type: .fatigue, severity: fatigue)],
                pain: pain,
                activityType: activityMinutes == nil ? nil : .walking, activityMinutes: activityMinutes,
                sleepHours: sleepHours, sleepQuality: sleepHours < 6 ? .poor : .good,
                medicationsTaken: meds, stress: rng.int(2, 6)))
        }
        return GoldenScenario(
            name: "medication-regions-sleep",
            description: "140 days: medication A first logged on day 60 (pelvic pain around 6 before, 4 after), medication B first logged 15 days ago, left-side pain on almost half of the days, fatigue higher after short nights.",
            today: Fixtures.day(139), days: days,
            medicationNames: [medicationA: "Demo medication A"])
    }

    // MARK: - G / H: suppression as periods of time (issue #28)

    /// Regular cycles, a suppression period in the middle (with some breakthrough bleeding), then
    /// regular cycles again.
    static var suppressionPeriodInHistory: GoldenScenario {
        var rng = Generator(state: 707)
        let early = periodStarts(first: 1, lengths: [28, 28, 28])          // starts 1, 29, 57, 85
        let late = periodStarts(first: 180, lengths: [28, 28, 28])         // starts 180, 208, 236, 264
        var days: [DaySnapshot] = []
        for offset in 0..<280 {
            let suppressedDay = offset >= 100 && offset <= 170
            let starts = early + late
            let cycleDay = suppressedDay ? nil : starts.last(where: { $0 <= offset }).map { offset - $0 }
            let nextStart = starts.first(where: { $0 > offset })
            let luteal = !suppressedDay && (nextStart.map { $0 - offset <= 10 } ?? false) && offset < 264 && !(offset > 85 && offset < 180)
            var flow: FlowIntensity? = (cycleDay ?? 99) < 5 && !(offset > 89 && offset < 180) ? .medium : nil
            if suppressedDay && offset % 17 == 0 { flow = .light }          // breakthrough bleeding
            let fatigue = clamp(3 + (luteal ? 4 : 0) + rng.int(-1, 1), 0, 10)
            var symptoms = [SymptomPoint(type: .pelvicPain, severity: rng.int(3, 6))]
            if luteal || rng.chance(0.25) { symptoms.append(SymptomPoint(type: .fatigue, severity: fatigue)) }
            days.append(Fixtures.snapshot(offset: offset, symptoms: symptoms, flow: flow, stress: rng.int(2, 7)))
        }
        return GoldenScenario(
            name: "suppression-period-in-history",
            description: "280 days: four natural cycles, a suppression period from day 100 to day 170 passed as a period (with breakthrough bleeding), then four natural cycles; fatigue mostly in the luteal days.",
            today: Fixtures.day(279), days: days,
            suppression: [(start: Fixtures.day(100), end: Fixtures.day(170))])
    }

    /// Regular cycles, then suppression that is still going on today.
    static var suppressedNowAfterNaturalCycles: GoldenScenario {
        var rng = Generator(state: 808)
        let starts = periodStarts(first: 1, lengths: [28, 28, 28, 28])     // 1, 29, 57, 85, 113
        var days: [DaySnapshot] = []
        for offset in 0..<200 {
            let suppressedDay = offset >= 130
            let cycleDay = suppressedDay ? nil : starts.last(where: { $0 <= offset }).map { offset - $0 }
            let caffeine = rng.chance(0.4)
            let headache = clamp(2 + (caffeine ? 4 : 0) + rng.int(-1, 1), 0, 10)
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .headache, severity: headache)],
                flow: (cycleDay ?? 99) < 4 ? .medium : (suppressedDay && offset % 19 == 0 ? .spotting : nil),
                foodTags: caffeine ? [.caffeine] : [.other],
                stress: rng.int(2, 7)))
        }
        return GoldenScenario(
            name: "suppressed-now-after-natural-cycles",
            description: "200 days: five natural cycles, then suppression from day 130 that is still going on (passed as an open period); headache clearly higher on caffeine days.",
            today: Fixtures.day(199), days: days,
            suppression: [(start: Fixtures.day(130), end: nil)])
    }

    // MARK: - I to L: sentence kinds the first eight histories do not produce
    //
    // Added with the German files: the engine writes these sentences in two languages, and a sentence
    // that no history produces is compared by no test. The comments say what each history is for.

    /// How OFTEN something was logged (the presence findings and the two recommendation headlines about
    /// "more often" / "less often"), a symptom that was never logged on the factor days, a difference
    /// two days later, and activity minutes that go with a symptom.
    static var loggedMoreOftenAndTwoDaysLater: GoldenScenario {
        var rng = Generator(state: 909)
        var days: [DaySnapshot] = []
        var sugar: [Bool] = []
        for offset in 0..<170 {
            let gluten = rng.chance(0.35)
            let hasSugar = rng.chance(0.3)
            let yoga = rng.chance(0.3)
            sugar.append(hasSugar)
            let sugarTwoDaysAgo = offset >= 2 && sugar[offset - 2]
            let minutes: Double? = yoga ? Double(rng.int(2, 9) * 10) : (rng.chance(0.4) ? Double(rng.int(1, 9) * 10) : nil)
            var symptoms = [SymptomPoint(type: .headache, severity: clamp(2 + (sugarTwoDaysAgo ? 4 : 0) + rng.int(-1, 1), 0, 10))]
            // Urinary symptoms are logged on many gluten days and on few others.
            if rng.chance(gluten ? 0.7 : 0.1) { symptoms.append(SymptomPoint(type: .urinary, severity: rng.int(3, 6))) }
            // GI symptoms are never logged on a yoga day.
            if !yoga && rng.chance(0.5) { symptoms.append(SymptomPoint(type: .giEndoBelly, severity: rng.int(3, 6))) }
            let fatigue = clamp(((minutes ?? 0) >= 60 ? 3 : ((minutes ?? 0) >= 30 ? 5 : 7)) + rng.int(-1, 1), 0, 10)
            symptoms.append(SymptomPoint(type: .fatigue, severity: fatigue))
            var food: [FoodTag] = [.other]
            if gluten { food.append(.glutenWheat) }
            if hasSugar { food.append(.highSugar) }
            days.append(Fixtures.snapshot(
                offset: offset, symptoms: symptoms,
                // No cycles: bleeding on many gluten days and on few others, every day marked suppressed
                // would remove the bleeding target, so the days are plain and the bleeding is irregular.
                flow: rng.chance(gluten ? 0.5 : 0.06) ? .light : nil,
                foodTags: food,
                activityType: minutes == nil ? nil : (yoga ? .yogaStretching : .walking), activityMinutes: minutes,
                stress: rng.int(2, 6)))
        }
        return GoldenScenario(
            name: "logged-more-often-and-two-days-later",
            description: "170 days: urinary symptoms and bleeding logged far more often on gluten days, GI symptoms never logged on yoga days, headache about 4 points higher two days after sugar, fatigue lower on days with more activity minutes.",
            today: Fixtures.day(169), days: days)
    }

    /// The flare card with its track record: a harder stretch of ten days every 110 days (far enough
    /// apart that the three months before the latest one are steady), the latest one began six days ago, and a food that goes with harder days was logged in the last days.
    static var recurringHarderStretches: GoldenScenario {
        var rng = Generator(state: 1010)
        var days: [DaySnapshot] = []
        for offset in 0..<400 {
            let age = 399 - offset
            // Stretches began 6, 116, 226 and 336 days ago and last ten days each.
            let stretch = stride(from: 6, to: 410, by: 110).contains { start in age <= start && age > start - 10 }
            let alcohol = rng.chance(stretch ? 0.75 : 0.1)
            let severity = clamp((stretch ? 7 : 3) + rng.int(-1, 1), 0, 10)
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)],
                foodTags: alcohol ? [.alcohol, .other] : [.other],
                stress: rng.int(2, 6)))
        }
        return GoldenScenario(
            name: "recurring-harder-stretches",
            description: "400 days of pelvic pain around 3 with ten days around 7 every 110 days; the latest such stretch began six days ago, alcohol is logged mostly in those stretches.",
            today: Fixtures.day(399), days: days)
    }

    /// Too few days for a tested finding, enough for an early pattern: three weeks, a food on about half
    /// of the days, pelvic pain a little higher on those days and noisy.
    static var earlyFoodPattern: GoldenScenario { earlyFoodPattern(seed: 1123) }

    static func earlyFoodPattern(seed: UInt64) -> GoldenScenario {
        var rng = Generator(state: seed)
        var days: [DaySnapshot] = []
        for offset in 0..<22 {
            let caffeine = rng.chance(0.5)
            var symptoms = [SymptomPoint(type: .pelvicPain, severity: clamp(4 + (caffeine ? 2 : 0) + rng.int(-2, 2), 0, 10))]
            // The same level in every week: "stayed about the same".
            symptoms.append(SymptomPoint(type: .fatigue, severity: 4))
            if rng.chance(0.4) { symptoms.append(SymptomPoint(type: .headache, severity: rng.int(3, 5))) }
            days.append(Fixtures.snapshot(
                offset: offset, symptoms: symptoms,
                foodTags: caffeine ? [.caffeine] : [.other],
                sleepQuality: rng.chance(0.3) ? .poor : .good))
        }
        return GoldenScenario(
            name: "early-food-pattern",
            description: "22 days logged daily: pelvic pain about 2 points higher on caffeine days, with as much noise; fatigue always 4.",
            today: Fixtures.day(21), days: days)
    }

    /// Ten days with a gap: four logged days at the start and today. The last 7 days hold too few
    /// logged days, and the engine says so.
    static var loggedAgainAfterAGap: GoldenScenario {
        let days = [0, 1, 2, 3, 9].map { offset in
            Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 4 + offset % 2),
                           SymptomPoint(type: .dyspareunia, severity: offset == 1 ? 5 : nil)],
                foodTags: offset % 2 == 0 ? [.caffeine] : [],
                mood: 3)
        }
        return GoldenScenario(
            name: "logged-again-after-a-gap",
            description: "Four logged days, a gap of five days, and today: the last 7 days hold one logged day, too few to describe.",
            today: Fixtures.day(9), days: days)
    }

    // MARK: - M / N: the week, slow changes (issue #27) and clots (issue #30)

    /// What must NOT become a finding, next to one that must: alcohol and headache both belong to the
    /// weekend, dairy and fatigue both change every few weeks, and pelvic pain really is higher on
    /// caffeine days.
    static var weekendsAndSlowChanges: GoldenScenario {
        var rng = Generator(state: 1212)
        var days: [DaySnapshot] = []
        for offset in 0..<150 {
            let weekday = Fixtures.calendar.component(.weekday, from: Fixtures.day(offset))
            let weekend = weekday == 1 || weekday == 7
            let dairyWeeks = (offset / 25) % 2 == 0
            let caffeine = rng.chance(0.45)
            var food: [FoodTag] = [.other]
            if rng.chance(weekend ? 0.85 : 0.1) { food.append(.alcohol) }
            if rng.chance(dairyWeeks ? 0.9 : 0.1) { food.append(.dairy) }
            if caffeine { food.append(.caffeine) }
            days.append(Fixtures.snapshot(
                offset: offset,
                symptoms: [SymptomPoint(type: .headache, severity: clamp((weekend ? 6 : 3) + rng.int(-1, 1), 0, 10)),
                           SymptomPoint(type: .fatigue, severity: clamp(((offset + 4) / 25 % 2 == 0 ? 6 : 4) + rng.int(-1, 1), 0, 10)),
                           SymptomPoint(type: .pelvicPain, severity: clamp(3 + (caffeine ? 3 : 0) + rng.int(-1, 1), 0, 10))],
                foodTags: food,
                stress: rng.int(2, 6)))
        }
        return GoldenScenario(
            name: "weekends-and-slow-changes",
            description: "150 days: alcohol and higher headache both on weekends, dairy and higher fatigue both in the same stretches of weeks, pelvic pain about 3 points higher on caffeine days. Only the last one is a finding.",
            today: Fixtures.day(149), days: days)
    }

    /// Clots logged before, during and after a suppression period that is over: only the bleeding days
    /// since then count, and they are too few for a comparison with the days before.
    static var clotsSinceSuppressionEnded: GoldenScenario {
        var rng = Generator(state: 1313)
        let starts = [2, 30, 58, 141, 169]
        var days: [DaySnapshot] = []
        for offset in 0..<180 {
            let suppressedDay = offset >= 70 && offset <= 130
            let cycleDay = starts.last(where: { $0 <= offset }).map { offset - $0 } ?? 99
            var flow: FlowIntensity? = cycleDay < 2 ? .heavy : (cycleDay < 4 ? .medium : nil)
            if suppressedDay { flow = offset % 20 == 0 ? .spotting : nil }
            days.append(Fixtures.snapshot(
                offset: offset, symptoms: [SymptomPoint(type: .pelvicPain, severity: rng.int(3, 6))],
                flow: flow, clots: flow == .heavy || flow == .spotting, stress: rng.int(2, 6)))
        }
        return GoldenScenario(
            name: "clots-since-suppression-ended",
            description: "180 days: three natural cycles, a suppression period from day 70 to day 130 (with spotting and clots), then two natural cycles; clots on the first two days of every bleeding.",
            today: Fixtures.day(179), days: days,
            suppression: [(start: Fixtures.day(70), end: Fixtures.day(130))])
    }
}
