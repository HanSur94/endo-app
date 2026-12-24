// EndoInsights — THE single public insight composition root (Phase 6, INST-04 / D-13/D-16 / SC1).
//
// Foundation ONLY — NO SwiftData/SwiftUI/UIKit (SC1). Pure — value-in/value-out, NO logging/print (V7).
//
// This is the ONE public entry point the app calls (D-13): it composes the descriptive `TrendsEngine`
// trends with the `CyclePhaseMapper` estimated-phase associations, then routes EVERY candidate through
// the single `HonestyGate` choke-point (under-sampled / below-floor WITHHELD, dismissed EXCLUDED,
// non-causal copy debug-asserted). `TrendsEngine` and `CyclePhaseMapper` are package-INTERNAL behind this
// facade — callers must not reach past the gate.
//
// SIGNATURE LOCKED (D-16): Phases 7/11/12 add more candidate producers to the composition WITHOUT
// changing this signature (the `context:` overload below is additive, issues #28/#30); Phase 8 renders the output and supplies `dismissed` from
// `Repository.dismissedSignalKeys()` (the live wiring is Phase 8 — out of scope here).
import Foundation

/// The single PUBLIC insight producer (D-13). Composes all candidate producers and routes them through
/// the mandatory `HonestyGate` (D-05/D-16).
public enum InsightsEngine {

    /// Produce the gated, dismissal-filtered insights for a stream of day snapshots.
    ///
    /// - Parameters:
    ///   - snapshots: the per-day value snapshots (order-independent).
    ///   - today:     injected reference date (never read from the clock inside) → deterministic.
    ///   - dismissed: the set of dismissed `signalKey`s to exclude (D-11). A `Set<String>` keeps the
    ///                engine PURE — no store access in the package (SC1); Phase 8 supplies it from the store.
    ///   - calendar:  injected calendar for day-bucketing (defaults to `.current`).
    /// - Returns: the honesty-gated `[Insight]` — under-sampled/below-floor withheld, dismissed excluded.
    public static func insights(
        from snapshots: [DaySnapshot],
        asOf today: Date,
        dismissed: Set<String>,
        calendar: Calendar = .current
    ) -> [Insight] {
        insights(from: snapshots, asOf: today, dismissed: dismissed, context: InsightsContext(), calendar: calendar)
    }

    /// The same run with the optional extra inputs (GitHub issues #28 and #30):
    ///   • `context.suppression`: the periods without a natural cycle. Given, they replace the per-day
    ///     `suppressed` flags; only cycle and bleeding outputs are gated, and only for the affected days.
    ///   • `context.medicationNames`: the user's names for their medications, for the per-medication cards.
    public static func insights(
        from snapshots: [DaySnapshot],
        asOf today: Date,
        dismissed: Set<String>,
        context: InsightsContext,
        calendar: Calendar = .current
    ) -> [Insight] {
        // Issue #28: suppression is resolved ONCE and every engine reads the same periods.
        let suppression = Suppression.resolve(
            context.suppression.map { Suppression(periods: $0, calendar: calendar) },
            snapshots: snapshots, calendar: calendar)
        // Issue #29: the correlation pipeline runs ONCE per recompute. Its typed findings are handed to
        // the two engines that build on them, instead of each of them running the pipeline again.
        let correlations = CorrelationEngine.analyze(
            from: snapshots, asOf: today, calendar: calendar, suppression: suppression)
        let candidates =
            // Issue #25: the descriptive overview cards (what changed, usual level, weekdays). They need
            // no test and appear in the first weeks; first among the trends.
            EarlyPatternsEngine.insights(from: snapshots, asOf: today, calendar: calendar)
            + TrendsEngine.trends(from: snapshots, asOf: today, calendar: calendar, suppression: suppression)
            // Issue #30: medications, pain regions, sleep hours, activity minutes and clots as descriptive cards.
            + LoggedDataEngine.insights(from: snapshots, asOf: today, calendar: calendar, suppression: suppression)
            + CyclePhaseMapper.insights(from: snapshots, asOf: today, calendar: calendar, suppression: suppression)
            + correlations.insights
            // Phase 11 (INST-05, D-08): re-framed associations. Concatenated AFTER the correlations they
            // derive from (matches the dashboard section order, D-06) and routed through the SAME single
            // HonestyGate below — no separate gating path.
            + RecommendationsEngine.recommendations(
                from: snapshots, asOf: today, calendar: calendar, findings: correlations.findings,
                suppression: suppression)
            // Phase 12 (INST-06): the composed flare card, routed through the SAME single HonestyGate.
            + FlareEngine.flareWarning(
                from: snapshots, asOf: today, calendar: calendar, findings: correlations.findings,
                suppression: suppression)
        // The medication names go in AFTER the gate: they are the user's own text, not engine copy.
        return LoggedDataEngine.resolveMedicationNames(
            in: HonestyGate.apply(candidates, dismissed: dismissed), names: context.medicationNames)
    }
}
