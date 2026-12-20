// UI-test and demo seed data (issue #50). DEBUG builds only: none of this is compiled into the App Store
// build, and `LaunchOptions` ignores every `-uitest-*` launch argument there.
//
// Every seed is paired with `-uitest-reset`, which builds the store in memory, so a fixture can never be
// written to a real local or iCloud store. Synthetic demo data only.
#if DEBUG
import Foundation
import SwiftData

/// The deterministic fixtures the UI tests, the store-screenshot tour and manual Simulator runs ask for
/// through `-uitest-seed-*` launch arguments.
enum UITestSeeds {

    /// Insert every seed the launch asked for. Does nothing unless `-uitest-reset` (the in-memory store)
    /// is also present.
    static func apply(_ options: LaunchOptions, to repo: SwiftDataRepository) {
        guard options.uiTestReset else { return }
        if options.seedInsights { seedThresholdCrossingInsights(into: repo) }
        if options.seedReport { seedReportRange(into: repo) }
        if options.seedRecommendations { seedRecommendationCorrelation(into: repo) }
        if options.seedFlare { seedFlareWarning(into: repo) }
        if options.seedDemo { seedDemoMonths(into: repo) }
        if options.seedScrub { seedScrubFixture(into: repo) }
        if options.seedExplore || options.seedExploreSuppressed {
            seedExploreFixture(into: repo, suppressed: options.seedExploreSuppressed)
        }
        if options.seedScatterLink { seedScatterCorrelation(into: repo) }
        if options.seedIrregularCycle { seedIrregularCycle(into: repo) }
    }

    /// Five bleeding runs 24, 35, 27 and 40 days apart (issue #44): enough cycles for a cycle day, but
    /// so irregular that the next window would span 26 days. Home must say so instead of showing it.
    static func seedIrregularCycle(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        for start in [130, 106, 71, 44, 4] {
            for dayOfRun in 0..<4 {
                guard let day = calendar.date(byAdding: .day, value: -start + dayOfRun, to: today) else { continue }
                try? repo.setBleeding(intensity: dayOfRun < 2 ? .medium : .light, clots: false, on: day)
            }
        }
    }

    /// The deterministic `-uitest-health-seed` fixture (T-09-06): a few Health samples for today across
    /// three domains, so the E2E can prove an imported value renders the "from Apple Health" badge and a
    /// Refresh imports + recomputes. PAIRED with the in-memory store; it never touches a real
    /// `HKHealthStore`. A second import finds nothing new and changes nothing.
    static func healthSeedFixture() -> FixtureHealthDataReading.Fixture {
        let day = Calendar.current.startOfDay(for: Date())
        let samples: [HealthSample] = [
            // Last night: 7.5 h asleep, ending this morning — counts for today (the wake-up day).
            HealthSample(uuid: UUID(), start: day.addingTimeInterval(-1 * 3600), end: day.addingTimeInterval(6.5 * 3600),
                         kind: .asleep),
            HealthSample(uuid: UUID(), start: day.addingTimeInterval(7 * 3600), end: day.addingTimeInterval(7 * 3600 + 35 * 60),
                         kind: .workout(.cardio)),
            HealthSample(uuid: UUID(), start: day.addingTimeInterval(8 * 3600), end: day.addingTimeInterval(8 * 3600),
                         kind: .dietaryEnergy),
        ]
        return .seed(samples: samples)
    }

    /// Test-only fixture seam (T-08-06): insert a deterministic, threshold-crossing symptom history so the
    /// engine reliably emits ≥1 `.trend` card for the dashboard E2E. Logs 21 consecutive days of one
    /// symptom (`pelvicPain`) — well past `HonestyGate.minSample(.trend) == 3` (RESEARCH Open Question 1
    /// recommends ~14–30 days). Best-effort; a seed failure must not crash a UI-test launch.
    static func seedThresholdCrossingInsights(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // 21 consecutive days ending today, ascending — a steady mid-high severity so a trend is emitted.
        for offset in stride(from: 21, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            try? repo.upsertSymptom(type: .pelvicPain, severity: 6, on: day)
        }
    }

    /// Test-only fixture seam (Plan 13-03): insert a deterministic scrub fixture so the chart-scrub E2E
    /// (ChartScrubUITests) can assert all THREE selection states. Clones `seedThresholdCrossingInsights`'s
    /// dense pelvicPain spine (21 days ending yesterday — well past `HonestyGate.minSample(.trend) == 3`)
    /// with two deliberate anomalies, BOTH inside the last-7 window so every window-card resolves the
    /// same state (RESEARCH Pitfall 6 — an out-of-window day is logged for the 30-day card but a gap for
    /// the 7-day card, making assertions ambiguous):
    ///   • offset 3 — SKIPPED entirely (the in-window GAP day → "Not logged")
    ///   • offset 2 — severity 0 (the logged-ZERO day → "Severity 0 of 10"; absence ≠ 0)
    ///   • offset 1 — severity 6 (the logged assertion day → "Severity 6 of 10")
    /// PAIRED with the in-memory `-uitest-reset` store; it can never touch a real store. Best-effort;
    /// a seed failure must not crash a UI-test launch. Does NOT modify `seedThresholdCrossingInsights`
    /// (four existing E2Es depend on its exact shape).
    static func seedScrubFixture(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        for offset in stride(from: 21, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            if offset == 3 { continue }            // the in-window gap day (never logged)
            let severity = offset == 2 ? 0 : 6     // the logged-zero day vs the dense spine
            try? repo.upsertSymptom(type: .pelvicPain, severity: severity, on: day)
        }
    }

    /// Test-only fixture seam (Plan 15-06): insert a deterministic MULTI-series dataset so the Explore-tab
    /// E2E (ExploreUITests) can assert per-scale lanes (EXPL-03), the single multi-series scrub tooltip
    /// (EXPL-05 — a real-unit readout line AND a per-series "Not logged" gap line on the SAME day), event
    /// ticks (EXPL-04), and the empty/sparse states (EXPL-07) via a11y ids + the `-uitest-select-day` seam,
    /// with NO scrub-gesture coordinates. Cloned from `seedScrubFixture`'s posture; does NOT modify it.
    ///
    /// Everything lands inside the LAST-7 window (the Phase-13 "all anomalies in last-7" rule) so a single
    /// `-uitest-select-day` resolves the SAME state in EVERY range preset (RESEARCH Pitfall 6). The seeded
    /// scrub day is **offset 1** (today-1), chosen so the multi-series tooltip exercises ALL three line kinds
    /// at once:
    ///   • `pelvicPain` severity (a 0…10 quantitative lane) — LOGGED severity 6 on offset 1 (a readout line),
    ///     with an in-window GAP day (offset 3, never logged → "Not logged") and a logged-ZERO day (offset 2,
    ///     severity 0 → a real point, distinct from a gap).
    ///   • `sleep.hours` (a SECOND quantitative lane on a DIFFERENT scale) — logged on the other in-window
    ///     days but a deliberate GAP on offset 1, so the scrub day shows sleep's per-series "Not logged" line
    ///     alongside pelvicPain's readout (the gap-honest multi-series proof).
    ///   • `food.dairy` (a presence/EVENT lane) — present on offset 1 (and others), so the scrub day also
    ///     carries an event "Logged" line and the event lane renders ticks, never a 0/1 line.
    ///
    /// When `suppressed` is `true` the latest `TreatmentState` is flipped to "suppressed" so the picker hides
    /// BOTH bleeding chips (T-15-11) — provable by the chip's ABSENCE. PAIRED with the in-memory
    /// `-uitest-reset` store; it can never touch a real store. Best-effort; a seed failure must not crash a
    /// UI-test launch.
    static func seedExploreFixture(into repo: SwiftDataRepository, suppressed: Bool) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // A dense 6-day spine ending yesterday (offsets 6…1), all inside the last-7 window. The two
        // deliberate pelvicPain anomalies (the GAP day + the logged-0 day) sit at offsets 3 and 2; offset 1
        // is the seeded scrub/assertion day.
        for offset in stride(from: 6, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }

            // ── Series 1: pelvicPain severity (0…10). offset 3 is the GAP (skipped); offset 2 is the logged
            //    ZERO; every other in-window day is the dense severity-6 spine.
            if offset != 3 {
                let severity = offset == 2 ? 0 : 6
                try? repo.upsertSymptom(type: .pelvicPain, severity: severity, on: day)
            }

            // ── Series 2: sleep hours (a DIFFERENT scale). Logged every in-window day EXCEPT offset 1, so
            //    the seeded scrub day (offset 1) is a sleep GAP → its tooltip line reads "Not logged" while
            //    pelvicPain reads a real value (the multi-series gap-honest proof). Distinct hours so the
            //    lane is a real shape, not a flat line.
            if offset != 1 {
                try? repo.setSleep(hours: offset % 2 == 0 ? 7.5 : 6.0, quality: .okay, on: day)
            }

            // ── Event series: a food tag (dairy). Present on the scrub day (offset 1) and a couple of others
            //    so the event lane renders occurrence ticks and the scrub-day tooltip shows an event line.
            if offset == 1 || offset == 4 || offset == 6 {
                try? repo.setFood(tags: [.dairy], freeText: nil, on: day)
            }
        }

        // The suppressed variant: append a "suppressed" TreatmentState so the latest snapshot's `suppressed`
        // flag drives the picker filter to hide the bleeding chips (T-15-11). Without this the default seed
        // is NOT suppressed, so the bleeding chips ARE offered (the normal chip-render path).
        if suppressed {
            try? repo.setSuppressed(true)
            // The no-cycle period covers the whole seeded history (it starts on the day it is switched
            // on unless the user moves the start back, issue #28).
            try? repo.setCurrentNoCyclePeriodStart(Calendar.current.date(byAdding: .year, value: -1, to: .now) ?? .now)
        }
    }

    /// Test-only fixture seam (T-10-13): insert a deterministic, POPULATED date range so the report
    /// builder produces a non-empty PDF over the "Last 30 days" preset (ReportFlowUITests, 10-03). Logs
    /// ~21 consecutive days of one symptom (`pelvicPain`) PLUS a daily factor (sleep) and a bleeding day,
    /// all within the last 30 days. PAIRED with the in-memory `-uitest-reset` store; it can never touch a
    /// real store. Best-effort; a seed failure must not crash a UI-test launch.
    static func seedReportRange(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // 21 consecutive days ending yesterday: symptoms + a sleep factor (so the report's symptoms +
        // daily-factor sections are non-empty and the legend surfaces a self-reported source label).
        for offset in stride(from: 21, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            try? repo.upsertSymptom(type: .pelvicPain, severity: 6, on: day)
            try? repo.setSleep(hours: 7, quality: .okay, on: day)
        }
        // A couple of bleeding days near the start of the window so the cycle section has flow to summarize.
        for offset in [20, 19] {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            try? repo.setBleeding(intensity: .medium, clots: false, on: day)
        }
    }

    /// Test-only fixture seam (Plan 11-01): insert a deterministic, STRONG dairy→pelvicPain correlation so
    /// the engine gates ONE `.correlation` → and (once Plan 03 wires the section) ONE `.recommendation` for
    /// the dashboard recommendation E2E. Logs ~22 consecutive days: on ~half the days dairy + pelvicPain
    /// severity 7, on the other ~half a DIFFERENT food (caffeine) + pelvicPain severity 2 — so the non-dairy
    /// days are honestly `.absent` for dairy (a day-with-any-log, A7), not unobserved. This mirrors the
    /// `strongAssociationFixture` shape (n=22 ≥ minSample(.correlation)==10, large |δ| → gated). PAIRED with
    /// the in-memory `-uitest-reset` store; it can never touch a real store. Best-effort.
    static func seedRecommendationCorrelation(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // 22 consecutive days ending today: alternate dairy/high-severity vs caffeine/low-severity by parity.
        for offset in 0..<22 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            if offset % 2 == 0 {
                try? repo.setFood(tags: [.dairy], freeText: nil, on: day)
                try? repo.upsertSymptom(type: .pelvicPain, severity: 7, on: day)
            } else {
                try? repo.setFood(tags: [.caffeine], freeText: nil, on: day)
                try? repo.upsertSymptom(type: .pelvicPain, severity: 2, on: day)
            }
        }
    }

    /// Test-only fixture seam (Plan 16-04, SCAT-04 POSITIVE deep-link case): insert a deterministic, STRONG
    /// `stress.high → pelvicPain` QUANTITATIVE correlation so the engine gates ONE `.correlation` whose
    /// signalKey is `correlation.stress.high.symptom.pelvicPain` — which the `ScatterDeepLink` resolver maps
    /// to two QUANTITATIVE axes (stress 0…10, pelvicPain severity 0…10), so the `.correlation` card's "See the
    /// days behind this" scatter-link affordance APPEARS (RESEARCH Pitfall 2 — the shipped dairy seed resolves
    /// to nil because dairy is presence-only, so it stays the NEGATIVE, affordance-absent case).
    ///
    /// Mirrors `seedRecommendationCorrelation`'s shape (22 consecutive days, alternating high/low by parity,
    /// n=22 ≥ `minSample(.correlation)==10`, large |δ| → gated) but logs STRESS via `setStress` instead of a
    /// food tag, so BOTH sides are quantitative rather than presence↔severity:
    ///   • EVEN offsets — `setStress(8)` (≥ `Factor.highStressThreshold == 7` ⇒ `stressHigh` PRESENT) +
    ///     `pelvicPain` severity 7 (a high-pain day).
    ///   • ODD offsets — `setStress(2)` (< 7 ⇒ `stressHigh` ABSENT, a day-with-any-log, honestly `.absent`) +
    ///     `pelvicPain` severity 2 (a low-pain day).
    /// The repeated `(stress 8, pain 7)` / `(stress 2, pain 2)` day-pairs ALSO give the scatter a dense
    /// both-logged cell (count-encoding — SCAT-02). PAIRED with the in-memory `-uitest-reset` store + DEBUG;
    /// it can never touch a real store. Best-effort; a seed failure must not crash a UI-test launch. Does NOT
    /// modify `seedRecommendationCorrelation` (the dairy NEGATIVE case depends on its exact shape).
    static func seedScatterCorrelation(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // 22 consecutive days ending today: alternate high-stress/high-pain vs low-stress/low-pain by parity.
        for offset in 0..<22 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            if offset % 2 == 0 {
                try? repo.setStress(8, on: day)   // ≥ highStressThreshold (7) ⇒ stress.high PRESENT
                try? repo.upsertSymptom(type: .pelvicPain, severity: 7, on: day)
            } else {
                try? repo.setStress(2, on: day)   // < 7 ⇒ stress.high ABSENT (a logged, honest .absent day)
                try? repo.upsertSymptom(type: .pelvicPain, severity: 2, on: day)
            }
        }
    }

    /// Test-only fixture seam (Plan 12-01): insert a deterministic ≥21-day symptom history with a RECENT
    /// rising-severity spine so the FlareEngine (Plan 02) gates ONE `.flare` warning — and (once Plan 03
    /// wires the calm section) the flare section renders FIRST — for the dashboard flare E2E. Logs 30
    /// consecutive days of one symptom (`pelvicPain`): the prior 20 days (offsets 30…11) at a calmer
    /// severity 3, the recent 10 days (offsets 10…1) at a higher severity 7 — a clear recent rise over a
    /// substantial history (n=30 ≥ minSample(.flare)==21). PAIRED with the in-memory `-uitest-reset` store;
    /// it can never touch a real store. Best-effort; a seed failure must not crash a UI-test launch.
    static func seedFlareWarning(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // 30 consecutive days ending yesterday. Prior 20 days (30…11) calmer (severity 3); recent 10 days
        // (10…1) higher (severity 7) so a recent rising spine exists over ≥21 days of evidence.
        for offset in stride(from: 30, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let severity = offset <= 10 ? 7 : 3
            try? repo.upsertSymptom(type: .pelvicPain, severity: severity, on: day)
        }
    }

    /// Test-only DEMO fixture seam: ~4 months (120 days, ending yesterday) of deterministic, realistic
    /// data so EVERY surface lights up at once for manual Simulator exploration — 4 bleeding cycles
    /// (~29-day rhythm, 5-day runs), cycle-modulated pelvic pain + dysmenorrhea + fatigue, two honest
    /// associations (dairy→pelvicPain, poor-sleep→next-day pain), food/activity/sleep/stress/mood
    /// factors, occasional fully-unlogged gap days (absence ≠ 0 stays visible in charts), and a mild
    /// RECENT rise so the calm flare card appears. Deterministic (offset arithmetic only, no RNG).
    /// PAIRED with the in-memory `-uitest-reset` store; it can never touch a real store. Best-effort.
    static func seedDemoMonths(into repo: SwiftDataRepository) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        for offset in stride(from: 120, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }

            // Honest gaps: roughly every 11th historic day is fully unlogged (skip recent week).
            if offset % 11 == 0 && offset > 7 { continue }

            // ── Cycle: a ~29-day rhythm with a 5-day bleed at the start of each cycle.
            let cycleDay = offset % 29   // 0…28; days 0–4 of the rhythm = menses
            let menses = cycleDay < 5
            if menses {
                let intensity: FlowIntensity = (cycleDay < 2) ? .heavy : (cycleDay < 4 ? .medium : .light)
                try? repo.setBleeding(intensity: intensity, clots: cycleDay < 2, on: day)
            }

            // ── Factors first (associations key off these).
            let dairyDay = offset % 3 == 0
            var tags: [FoodTag] = dairyDay ? [.dairy] : [.caffeine]
            if offset % 13 == 0 { tags.append(.highSugar) }
            try? repo.setFood(tags: tags, freeText: nil, on: day)

            let poorSleepNight = offset % 7 < 2   // ~2 nights/week poor sleep
            try? repo.setSleep(hours: poorSleepNight ? 5.5 : 7.5,
                               quality: poorSleepNight ? .poor : (offset % 5 == 0 ? .good : .okay),
                               on: day)

            if offset % 4 != 1 {   // activity most days, honest skips
                let yoga = offset % 5 == 0
                try? repo.setActivity(type: yoga ? .yogaStretching : .walking,
                                      minutes: yoga ? 25 : 35,
                                      intensity: yoga ? .low : .medium, on: day)
            }
            try? repo.setStress(poorSleepNight ? 4 : 2, on: day)
            try? repo.setMood(menses ? 2 : 4, on: day)

            // ── Symptoms: baseline modulated by cycle phase + the two seeded associations + a recent rise.
            // Prior-day poor sleep bumps today's pain (offset+1's night was poor when (offset+1) % 7 < 2).
            let afterPoorSleep = (offset + 1) % 7 < 2
            var pain = 2
            if menses { pain += 3 }
            if dairyDay { pain += 2 }
            if afterPoorSleep { pain += 1 }
            if offset <= 7 { pain += 2 }          // the mild recent rise (calm flare hint)
            try? repo.upsertSymptom(type: .pelvicPain, severity: min(pain, 9), on: day)
            if menses {
                try? repo.upsertSymptom(type: .dysmenorrhea, severity: min(pain + 1, 10), on: day)
                try? repo.setPainPoint(region: .lowerAbdomenPelvis, severity: min(pain, 9), on: day)
            }
            try? repo.upsertSymptom(type: .fatigue, severity: menses ? 6 : (poorSleepNight ? 5 : 3), on: day)
            if offset % 6 == 0 {
                try? repo.upsertSymptom(type: .giEndoBelly, severity: dairyDay ? 6 : 3, on: day)
            }

            if cycleDay == 0 {
                try? repo.setNote("Period started today.", on: day)
            }
        }
    }
}
#endif
