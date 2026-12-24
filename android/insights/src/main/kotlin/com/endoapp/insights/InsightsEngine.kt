// EndoInsights (:insights) — THE single public insight composition root.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/InsightsEngine.swift` (Phase 6, INST-04 /
// D-13/D-16 / SC1 / V7). Pure-JVM — value-in / value-out, NO logging (BoundaryLint is the proof). Per
// Pattern 2 the injected Swift `Calendar` is DROPPED (LocalDate is the zone-free day identity).
//
// This is the ONE public entry point the app calls (D-13): it composes the five candidate producers —
// `TrendsEngine` (descriptive trends), `CyclePhaseMapper` (estimated-phase associations),
// `CorrelationEngine` (factor↔symptom associations), `RecommendationsEngine` (re-framed discussion
// prompts), `FlareEngine` (the calm early-warning) — then routes EVERY candidate through the single
// `HonestyGate` choke-point (under-sampled / below-floor WITHHELD, dismissed EXCLUDED, forbidden copy
// fail-closed-dropped). All five producers are package-INTERNAL behind this facade — callers must not
// reach past the gate.
//
// SIGNATURE LOCKED (D-16): this is the stable contract Phase 18's `SnapshotProjector` targets. Additional
// candidate producers compose WITHOUT changing this signature; Phase 18 supplies `dismissed` from the
// repository's dismissed-signalKeys set (the live wiring is out of scope here).
package com.endoapp.insights

import java.time.LocalDate

/** The single PUBLIC insight producer (D-13). Composes all candidate producers and routes them through
 *  the mandatory `HonestyGate` (D-05/D-16). */
object InsightsEngine {

    /** Produce the gated, dismissal-filtered insights for a stream of day snapshots.
     *
     *  @param from      the per-day value snapshots (order-independent).
     *  @param asOf      the injected reference date (never read from the clock inside) -> deterministic.
     *  @param dismissed the set of dismissed `signalKey`s to exclude (D-11). A `Set<String>` keeps the
     *                   engine PURE — no store access in the package (SC1); Phase 18 supplies it.
     *  @return the honesty-gated insights — under-sampled / below-floor withheld, dismissed excluded. */
    fun insights(
        from: List<DaySnapshot>,
        asOf: LocalDate,
        dismissed: Set<String> = emptySet(),
    ): List<Insight> = insights(from, asOf, dismissed, InsightsContext())

    /** The same run with the optional extra inputs (GitHub issues #28 and #30):
     *    - `context.suppression`: the periods without a natural cycle. Given, they replace the per-day
     *      `suppressed` flags; only cycle and bleeding outputs are gated, and only for the affected days.
     *    - `context.medicationNames`: the user's names for their medications, for the per-medication cards. */
    fun insights(
        from: List<DaySnapshot>,
        asOf: LocalDate,
        dismissed: Set<String>,
        context: InsightsContext,
    ): List<Insight> {
        // Issue #28: suppression is resolved ONCE and every engine reads the same periods.
        val suppression = Suppression.resolve(context.suppression?.let { Suppression.of(it) }, from)
        // Issue #29: the correlation pipeline runs ONCE per recompute. Its typed findings are handed to the
        // two engines that build on them, instead of each of them running the pipeline again.
        val correlations = CorrelationEngine.analyze(from = from, asOf = asOf, suppression = suppression)
        val candidates =
            // Issue #25: the descriptive overview cards (what changed, usual level, weekdays). They need no
            // test and appear in the first weeks; first among the trends.
            EarlyPatternsEngine.insights(from = from, asOf = asOf) +
                TrendsEngine.trends(from = from, asOf = asOf, explicit = suppression) +
                // Issue #30: medications, pain regions, sleep hours, activity minutes and clots as descriptive cards.
                LoggedDataEngine.insights(from = from, asOf = asOf, explicit = suppression) +
                CyclePhaseMapper.insights(from = from, asOf = asOf, suppression = suppression) +
                correlations.insights +
                // Phase 11 (INST-05, D-08): re-framed associations. Concatenated AFTER the correlations they
                // derive from and routed through the SAME single HonestyGate below — no separate gating path.
                RecommendationsEngine.recommendations(from, asOf, correlations.findings, suppression) +
                // Phase 12 (INST-06): the composed flare card, routed through the SAME single HonestyGate.
                FlareEngine.flareWarning(from, asOf, correlations.findings, suppression)
        // The names go in AFTER the gate: they are the user's own text, not engine copy.
        return LoggedDataEngine.resolveNames(HonestyGate.apply(candidates, dismissed), context.medicationNames)
    }
}
