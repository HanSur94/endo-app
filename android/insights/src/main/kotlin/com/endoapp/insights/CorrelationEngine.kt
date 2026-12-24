// EndoInsights (:insights) — the `.correlation` producer (the statistically-intricate honesty engine).
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/CorrelationEngine.swift` (Phase 7 / INST-03 /
// D-04..D-18 / SC1). Pure-JVM (no android./androidx.; `java.time.LocalDate` + `java.util.Locale` only —
// BoundaryLint is the proof). Mirrors `CyclePhaseMapper`'s shape EXACTLY: an `object` namespace, one
// `insights(from, asOf)` entry, `Equatable` `List<Insight>` output — the SAME snapshots + the SAME injected
// `today` → an equal `List<Insight>`. Per Pattern 2 the injected Swift `Calendar` is DROPPED (LocalDate is
// zone-free day identity); `startOfDay` is a no-op.
//
// THE DELIVERABLE IS THE SUPPRESSION (D-18). The engine emits a `.correlation` Insight ONLY for the top-5
// survivors that clear the three-AND hard gate (n ≥ minSample & each group ≥ 3, |δ|/|RD| ≥ the medium
// floor, AND pass ONE BH-FDR pass at q=0.10 over ALL tested pairs). An under-sampled / spurious /
// multiple-comparison-flood pair never clears the gate → it is NOT emitted (zero false positives). The
// cycle-phase factor derives ONLY from `CyclePhaseMapper`'s windows, so a suppressed/irregular stream
// yields no phase windows → no `factor.cyclePhase.*` pair is ever tested (D-04 BY CONSTRUCTION).
//
// WHAT A PAIR IS (December 2026, GitHub issues #26, #27, #28, #29) — the same as in the Swift engine:
//   • a factor, a target and a LAG: the factor on the same day, the day before, or two days before (#26).
//     All lags sit in the SAME false-discovery family.
//   • a factor counts as absent only when its part of the log was used that day (#27, `Factor.stateOf`).
//   • the comparison is made WITHIN the estimated cycle phase when a cycle model exists (#27), and the
//     p-value is exact for small samples (`CorrelationStats`).
//   • at most ONE finding per factor and target is shown: not both arms, not several lags, and not
//     "activity" next to a specific activity (#27).
//   • a suppressed day has no phase label and is left out of the bleeding target (#28).
//   • the pipeline runs once per recompute ([analyze]), with one rank pass per pair (#29).
//
// SINGLE SOURCE OF TRUTH: the per-pair sample floor reads [correlationMinSample] — the ONE correlation
// floor (mirrors `HonestyGate.minSample(for: .correlation) == 10`, which lands in 17-08). No second magic
// number. This engine does NOT touch `HonestyGate` / `InsightsEngine`.
package com.endoapp.insights

import java.time.DayOfWeek
import java.time.LocalDate
import java.util.Locale
import kotlin.math.abs

/** Pure `.correlation` producer. No store, no UI, no I/O, no logging — value-in / value-out. */
object CorrelationEngine {

    // MARK: - Tuning constants (named — no buried literals; 07-RESEARCH A4/A6/§6).

    /** Benjamini–Hochberg false-discovery-rate target, over the FULL candidate set (D-06, A4). */
    const val fdrQ: Double = 0.10

    /** The top-N strongest gate-eligible survivors emitted (D-10, A6) — caps the flood at the source. */
    const val topN: Int = 5

    /** The lags a factor is tested at, in days (issue #26): the same day, the day before the target day,
     *  two days before it. */
    val lagDays: List<Int> = listOf(0, 1, 2)

    /** The per-pair sample floor (Phase 7 D-14/A1). WIRED (17-08) to `HonestyGate.minSample(CORRELATION)`
     *  — the ONE source of truth now that the gate exists. This producer self-gates at the SAME floor the
     *  gate enforces, so the gate's min-sample backstop never count-drops a valid correlation survivor. */
    private val correlationMinSample: Int = HonestyGate.minSample(InsightKind.CORRELATION)

    /** The weekday check (issue #27): the largest p the comparison within weekdays and weekend days may have. */
    const val weekdayCheckMaxP: Double = 0.05

    // Cliff's-δ effect-magnitude floors (severity arm) — the locked Romano bands (07-RESEARCH §2A).
    private const val severityMediumFloor: Double = 0.33
    private const val severityLargeFloor: Double = 0.474

    // Risk-difference effect-magnitude floors (presence arm) — the locked RD bands (07-RESEARCH §2B).
    private const val presenceMediumFloor: Double = 0.20
    private const val presenceLargeFloor: Double = 0.35

    // MARK: - Entry points.

    /** The `.correlation` `List<Insight>` for these snapshots as of the injected [asOf] day (never read from
     *  the clock inside → deterministic). */
    fun insights(from: List<DaySnapshot>, asOf: LocalDate): List<Insight> = analyze(from, asOf, null).insights

    /** ONE run of the correlation pipeline, in both shapes its consumers need (GitHub issue #29).
     *  `InsightsEngine` calls this once per recompute and hands [findings] to `RecommendationsEngine` and
     *  `FlareEngine`, so the pair statistics are no longer computed three times. */
    internal class Analysis(
        /** The `.correlation` insights: the gated findings, then the early patterns (issue #25). */
        val insights: List<Insight>,
        /** The gated findings as typed values, same order. Early patterns are NOT in here. */
        val findings: List<CorrelationFinding>,
    )

    internal fun analyze(from: List<DaySnapshot>, asOf: LocalDate, suppression: Suppression? = null): Analysis {
        val result = pipeline(from = from, asOf = asOf, explicit = suppression)
        return Analysis(
            insights = result.survivors.map { it.makeInsight() } + result.emerging.map { it.makeEmergingInsight() },
            findings = result.survivors.map { it.makeFinding() },
        )
    }

    // MARK: - Early patterns (GitHub issue #25)

    /** False-discovery rate for an EARLY pattern: about one in four of them is expected to be chance.
     *  The gated findings keep [fdrQ] (one in ten). */
    const val emergingQ: Double = 0.25

    /** At most this many early patterns are shown. */
    const val emergingTopN: Int = 2

    /** With this many observed days a pattern is no longer "early": it either cleared the gate or it did not. */
    const val emergingMaxDays: Int = 60

    /** The observed days the early card names as "a firmer picture". */
    const val firmerPictureDays: Int = 30

    /** PACKAGE-INTERNAL typed accessor. Returns EXACTLY the survivors [insights] emits, in the SAME order,
     *  as typed [CorrelationFinding]s carrying a `direction` recovered from the SIGNED effect — NEVER by
     *  parsing the audited public `.correlation` copy. */
    internal fun scoredCandidates(
        from: List<DaySnapshot>,
        asOf: LocalDate,
        suppression: Suppression? = null,
    ): List<CorrelationFinding> = analyze(from, asOf, suppression).findings

    private class PipelineResult(val survivors: List<ScoredCandidate>, val emerging: List<Candidate>)

    /** The pipeline once, for both outputs: the gated `survivors` and the `emerging` early patterns. */
    private fun pipeline(from: List<DaySnapshot>, asOf: LocalDate, explicit: Suppression?): PipelineResult {
        // (0) DEFEND THE PACKAGE BOUNDARY (CR-01/WR-04): collapse to ONE snapshot per `day` (keep the LAST
        //     by input order), then sort by day, so every array below runs parallel to a clean,
        //     de-duplicated, ordered stream.
        val snapshots = from.associateBy { it.day }.values.sortedBy { it.day }
        val suppression = Suppression.resolve(explicit, snapshots)

        // (1) Label every day with its estimated CyclePhase via the shared cycle model (D-04/D-17).
        //     Suppressed days, and every day of an irregular or under-sampled history, have no label.
        val phases = cyclePhaseLabels(snapshots, suppression)

        // (2) The target side of every pair, read once (#29); the stratum of every day (#27): its estimated
        //     phase, or "no phase" for a day outside every window.
        val table = DayTable(snapshots, suppression)
        val phaseStrata = IntArray(snapshots.size) { index ->
            phases[index]?.let { CyclePhase.entries.indexOf(it) + 1 } ?: 0
        }
        val oneStratum = IntArray(snapshots.size)
        val strataCount = CyclePhase.entries.size + 1
        val indexByDay = HashMap<LocalDate, Int>()
        snapshots.forEachIndexed { index, snap -> indexByDay[snap.day] = index }
        // For the dependence and weekday checks (#27): a running day number, and Saturday/Sunday or not.
        val dayNumbers = LongArray(snapshots.size) { snapshots[it].day.toEpochDay() }
        val isWeekend = BooleanArray(snapshots.size) {
            val weekday = snapshots[it].day.dayOfWeek
            weekday == DayOfWeek.SATURDAY || weekday == DayOfWeek.SUNDAY
        }

        // (3) Enumerate the bounded (factor × lag × target) pairs (D-09), build a candidate per pair that
        //     clears the sample floor + per-group minimum. Defer FDR + confidence (need ALL p-values first).
        val factors = enumerateFactors(anyPhaseLabel = phases.any { it != null })
        val candidates = mutableListOf<Candidate>()

        for (factor in factors) {
            val sameDay = List(snapshots.size) { index -> Factor.stateOf(factor, snapshots[index], phases[index]) }
            // A cycle-phase factor IS the stratum, so it is compared across the whole history, and it has
            // no lag (the phase of the day before is nearly always the same phase).
            val isPhaseFactor = factor is Factor.CyclePhaseFactor
            val strata = if (isPhaseFactor) oneStratum else phaseStrata

            for (lag in if (isPhaseFactor) listOf(0) else lagDays) {
                // The factor's state `lag` days before each target day; a day without a snapshot that many
                // days earlier is unobserved for this lag.
                val states = if (lag == 0) sameDay else List(snapshots.size) { index ->
                    indexByDay[snapshots[index].day.minusDays(lag.toLong())]?.let { sameDay[it] } ?: FactorState.UNOBSERVED
                }
                val pair = PairContext(factor, lag, states, strata, strataCount, phaseStrata, dayNumbers, isWeekend)

                // Severity arm + presence arm, per symptom; bleeding presence arm (OQ3). Excluded pairs are
                // skipped BEFORE they become candidates, so they neither surface nor count toward the
                // number of tests the FDR step corrects for.
                for (symptom in SymptomType.entries) {
                    if (isExcludedPair(factor, symptom)) continue
                    severityCandidate(pair, symptom, table)?.let { candidates.add(it) }
                    presenceCandidate(pair, PresenceTarget.Symptom(symptom), table)?.let { candidates.add(it) }
                }
                if (!isExcludedPair(factor, null)) {
                    presenceCandidate(pair, PresenceTarget.Bleeding, table)?.let { candidates.add(it) }
                }
            }
        }

        if (candidates.isEmpty()) return PipelineResult(emptyList(), emptyList())

        // (4) Collect ALL K p-values and run BH-FDR ONCE over the full candidate set (NEVER per-pair).
        //     Every lag of every pair is in this one family (#26).
        val pValues = candidates.map { it.pValue }
        val passingIndices = CorrelationStats.benjaminiHochbergPasses(pValues, q = fdrQ)

        // (5) Map each candidate to its InsightConfidence via the three-AND gate (effect floor, n, FDR).
        val scored = candidates.mapIndexed { idx, candidate ->
            val confidence = CorrelationStats.confidence(
                effectMag = candidate.effectMagnitude,
                n = candidate.pairedDays,
                minN = correlationMinSample, // SSOT: the ONE correlation floor (WR-01).
                mediumFloor = candidate.mediumFloor,
                largeFloor = candidate.largeFloor,
                passedFDR = passingIndices.contains(idx),
            )
            ScoredCandidate(candidate = candidate, confidence = confidence)
        }

        // (6) Deterministic order: confidence desc, effectMag desc, pairedDays desc, signalKey asc.
        val sorted = scored.sortedWith(
            compareByDescending<ScoredCandidate> { it.confidence }
                .thenByDescending { it.candidate.effectMagnitude }
                .thenByDescending { it.candidate.pairedDays }
                .thenBy { it.candidate.signalKey },
        )

        // (7) Emit ONLY the top-5 surviving candidates whose confidence >= LOW, ONE per factor and target
        //     (#27): the strongest of its arms and lags, in the order above.
        val shown = ShownPairs()
        val survivors = mutableListOf<ScoredCandidate>()
        for (entry in sorted) {
            if (survivors.size >= topN) break
            if (entry.confidence < InsightConfidence.LOW) continue
            if (shown.claim(entry.candidate)) survivors.add(entry)
        }

        // (8) Early patterns (issue #25): pairs the gate withheld that still have a medium effect and clear
        //     the looser `emergingQ` over the SAME family of tests, while the data is young. A factor and
        //     target already shown (by any arm or lag) is not repeated as an early pattern.
        val emergingPasses = CorrelationStats.benjaminiHochbergPasses(pValues, q = emergingQ)
        val emerging = mutableListOf<Candidate>()
        val eligible = candidates
            .filterIndexed { idx, c ->
                emergingPasses.contains(idx) && !passingIndices.contains(idx) &&
                    c.effectMagnitude >= c.mediumFloor && c.pairedDays < emergingMaxDays
            }
            .sortedWith(
                compareBy<Candidate> { it.pValue }
                    .thenByDescending { it.effectMagnitude }
                    .thenBy { it.signalKey },
            )
        for (candidate in eligible) {
            if (emerging.size >= emergingTopN) break
            if (shown.claim(candidate)) emerging.add(candidate)
        }
        return PipelineResult(survivors, emerging)
    }

    // MARK: - One finding per factor and target (GitHub issue #27).

    /** Which (factor, target) pairs already have a card. The severity and the presence arm of a pair, and
     *  its three lags, are ONE pair. "Any activity" and a specific activity for the same target are the
     *  same statement at two levels of detail, so only the first of them is shown. */
    private class ShownPairs {
        private val taken = HashSet<String>()

        /** `true` (and the pair is recorded) when no card for this factor and target exists yet. */
        fun claim(candidate: Candidate): Boolean {
            val own = "${candidate.factorKey}|${candidate.targetKey}"
            if (own in taken) return false
            val anyActivity = Factor.ActivityPresent.key
            val marker = "activity.*"
            val isAnyActivity = candidate.factorKey == anyActivity
            val isSpecificActivity = !isAnyActivity && candidate.factorKey.startsWith("activity.")
            if (isAnyActivity && "$marker|${candidate.targetKey}" in taken) return false
            if (isSpecificActivity && "$anyActivity|${candidate.targetKey}" in taken) return false
            taken.add(own)
            if (isSpecificActivity) taken.add("$marker|${candidate.targetKey}")
            return true
        }
    }

    // MARK: - (1) Cycle-phase labelling — reuse CyclePhaseMapper's windows VERBATIM (D-04/D-17).

    /** The estimated `CyclePhase?` of every snapshot day (parallel to `snapshots`), from the shared
     *  `CyclePhaseMapper.cycleModel`. Suppressed/irregular/under-sampled → no windows → every label is
     *  `null` → no phase factor (D-04). */
    private fun cyclePhaseLabels(snapshots: List<DaySnapshot>, suppression: Suppression): List<CyclePhase?> {
        val windows = CyclePhaseMapper.cycleModel(snapshots, suppression)?.windows
            ?: return List(snapshots.size) { null }
        return snapshots.map { CyclePhaseMapper.phase(it.day, windows) }
    }

    // MARK: - Pairs that are never tested (mirrors Swift `isExcludedPair`).

    /** `true` for a (factor, target) pair whose association says nothing the user does not already know, or
     *  that reads backwards. `symptom == null` is the bleeding target. The rule holds at every lag.
     *    - medication / as-needed pain relief × anything: people take them BECAUSE of the symptom, so a
     *      co-occurrence would read as "pain is higher on days with pain relief".
     *    - low mood (the factor) × low mood (the symptom): the same thing logged twice.
     *    - any cycle phase × bleeding: the phases are derived from the bleeding days.
     *    - menstrual phase × period pain: period pain is pain during the period by definition. */
    internal fun isExcludedPair(factor: Factor, symptom: SymptomType?): Boolean = when (factor) {
        Factor.MedicationTaken, Factor.PrnTaken -> true
        Factor.MoodLow -> symptom == SymptomType.LOW_MOOD
        is Factor.CyclePhaseFactor ->
            symptom == null || (factor.phase == CyclePhase.MENSTRUAL && symptom == SymptomType.DYSMENORRHEA)
        is Factor.Food, Factor.ActivityPresent, is Factor.Activity, Factor.SleepPoor, Factor.StressHigh -> false
    }

    // MARK: - (2) Factor enumeration — the bounded factor set (D-09), in a deterministic order.

    /** The bounded factor families (07-RESEARCH §1). The cycle-phase family is included ONLY if at least one
     *  day carries a non-null phase label (suppressed/irregular → none → no phase pairs tested, D-04). */
    private fun enumerateFactors(anyPhaseLabel: Boolean): List<Factor> {
        val factors = mutableListOf<Factor>()
        factors += FoodTag.entries.map { Factor.Food(it) }
        factors += Factor.ActivityPresent
        factors += ActivityType.entries.map { Factor.Activity(it) }
        factors += Factor.SleepPoor
        factors += Factor.StressHigh
        factors += Factor.MoodLow
        factors += Factor.MedicationTaken
        factors += Factor.PrnTaken

        // Cycle-phase factors only when SOME day has a phase label (D-04 by construction).
        if (anyPhaseLabel) factors += CyclePhase.entries.map { Factor.CyclePhaseFactor(it) }

        // Deterministic key order (Pitfall 4) — sort the whole set by stable key before testing.
        return factors.sortedBy { it.key }
    }

    // MARK: - (3) Per-pair candidate construction (severity arm + presence arm).

    /** What a presence-arm factor is correlated against (D-09: each symptom, plus bleeding per OQ3). */
    private sealed interface PresenceTarget {
        val keyFragment: String

        data class Symptom(val type: SymptomType) : PresenceTarget {
            override val keyFragment: String get() = "symptom.${type.raw}"
        }

        data object Bleeding : PresenceTarget {
            override val keyFragment: String get() = "bleeding"
        }
    }

    /** The factor side of a pair: the factor, its lag, its state on (or before) every target day, and the
     *  stratum of every target day. */
    private class PairContext(
        val factor: Factor,
        val lag: Int,
        val states: List<FactorState>,
        val strata: IntArray,
        val strataCount: Int,
        /** The cycle phase of every day as an index, also for the phase factor (which has one stratum). */
        val phaseLevels: IntArray,
        val dayNumbers: LongArray,
        val isWeekend: BooleanArray,
    ) {
        /** `food.dairy`, or `food.dairy.lag1` for the day before. */
        val keyFragment: String get() = if (lag == 0) factor.key else "${factor.key}.lag$lag"
    }

    /** Severity arm: Cliff's δ + mean difference + rank-test p over the two groups of non-null severities
     *  for `symptom`, split by the factor's observed state and compared within each stratum. Null
     *  severities are EXCLUDED (absence ≠ 0): this arm speaks about the days the symptom was logged with a
     *  severity, and its copy says so.
     *
     *  DECISION (issue #27): a day without the symptom is NOT counted as severity 0. The app cannot tell
     *  "no pain" from "did not log it"; the full reasoning is at the Swift function of the same name. */
    private fun severityCandidate(pair: PairContext, symptom: SymptomType, table: DayTable): Candidate? {
        val severities = table.severity[symptom] ?: return null // never logged with a severity
        val present = List(pair.strataCount) { mutableListOf<Double>() }
        val absent = List(pair.strataCount) { mutableListOf<Double>() }
        for (index in pair.states.indices) {
            // ONE OBSERVATION PER DAY (WR-02): `DayTable` already reduced a day to its max recorded severity.
            val s = severities[index] ?: continue
            when (pair.states[index]) {
                FactorState.PRESENT -> present[pair.strata[index]].add(s)
                FactorState.ABSENT -> absent[pair.strata[index]].add(s)
                FactorState.UNOBSERVED -> {}
            }
        }
        // Only strata with BOTH groups can compare anything; the others leave the pair.
        val strata = (0 until pair.strataCount).mapNotNull { k ->
            if (present[k].isEmpty() || absent[k].isEmpty()) null else CorrelationStats.RankStratum(present[k], absent[k])
        }
        val presentDays = strata.sumOf { it.present.size }
        val absentDays = strata.sumOf { it.absent.size }
        val pairedDays = presentDays + absentDays
        if (!passesSampleFloor(pairedDays = pairedDays, present = presentDays, absent = absentDays)) return null
        // Issue #29: ONE rank pass per stratum gives both Cliff's δ and the p-value.
        val ranks = CorrelationStats.stratifiedRanks(strata) ?: return null
        val meanDiff = CorrelationStats.stratifiedMeanDifference(strata) ?: return null
        val p = robustP(
            CorrelationStats.stratifiedRankP(strata), pair, values = severities,
            effect = ranks.delta, floor = severityMediumFloor,
        )

        return Candidate(
            signalKey = "correlation.${pair.keyFragment}.symptom.${symptom.raw}",
            factorKey = pair.factor.key,
            targetKey = "symptom.${symptom.raw}",
            lag = pair.lag,
            withinPhase = strata.size > 1,
            factorLabel = pair.factor.displayLabel,
            targetLabel = CyclePhaseMapper.displayName(symptom),
            arm = Arm.Severity(meanDiff = meanDiff),
            effectMagnitude = abs(ranks.delta),
            pairedDays = pairedDays,
            pValue = p,
            mediumFloor = severityMediumFloor,
            largeFloor = severityLargeFloor,
        )
    }

    /** Presence arm: a 2×2 per stratum over observed days → risk difference + risk ratio + exact p. The
     *  target is "logged that day". */
    private fun presenceCandidate(pair: PairContext, target: PresenceTarget, table: DayTable): Candidate? {
        val logged: BooleanArray
        val observed: BooleanArray?
        when (target) {
            is PresenceTarget.Symptom -> {
                // A symptom that was never logged is still a tested pair (all-false column): it stays in
                // the family of tests the false-discovery step corrects for.
                logged = table.logged[target.type] ?: table.neverLogged
                observed = null
            }
            is PresenceTarget.Bleeding -> {
                logged = table.bleeding
                observed = table.bleedingObserved // a suppressed day says nothing about bleeding (#28)
            }
        }
        // a: factor+ & target+, b: factor+ & target-, c: factor- & target+, d: factor- & target-
        val a = IntArray(pair.strataCount)
        val b = IntArray(pair.strataCount)
        val c = IntArray(pair.strataCount)
        val d = IntArray(pair.strataCount)
        for (index in pair.states.indices) {
            if (observed != null && !observed[index]) continue
            val k = pair.strata[index]
            when (pair.states[index]) {
                FactorState.PRESENT -> if (logged[index]) a[k] += 1 else b[k] += 1
                FactorState.ABSENT -> if (logged[index]) c[k] += 1 else d[k] += 1
                FactorState.UNOBSERVED -> {}
            }
        }
        val strata = (0 until pair.strataCount).mapNotNull { k ->
            val t = CorrelationStats.TableStratum(a[k], b[k], c[k], d[k])
            if (t.factorDays > 0 && t.otherDays > 0) t else null
        }
        val presentDays = strata.sumOf { it.factorDays }
        val absentDays = strata.sumOf { it.otherDays }
        val pairedDays = presentDays + absentDays
        if (!passesSampleFloor(pairedDays = pairedDays, present = presentDays, absent = absentDays)) return null
        val rd = CorrelationStats.stratifiedRiskDifference(strata) ?: return null
        val rr = CorrelationStats.stratifiedRiskRatio(strata)
        val p = robustP(
            CorrelationStats.stratifiedExactTableP(strata), pair,
            values = Array(logged.size) { index ->
                if (observed != null && !observed[index]) null else if (logged[index]) 1.0 else 0.0
            },
            effect = rd, floor = presenceMediumFloor,
        )

        val targetLabel = when (target) {
            is PresenceTarget.Symptom -> CyclePhaseMapper.displayName(target.type)
            is PresenceTarget.Bleeding -> loc("bleeding", "Blutungen")
        }

        return Candidate(
            signalKey = "correlation.${pair.keyFragment}.${target.keyFragment}",
            factorKey = pair.factor.key,
            targetKey = target.keyFragment,
            lag = pair.lag,
            withinPhase = strata.size > 1,
            factorLabel = pair.factor.displayLabel,
            targetLabel = targetLabel,
            arm = Arm.Presence(riskRatio = rr),
            effectMagnitude = abs(rd),
            pairedDays = pairedDays,
            pValue = p,
            mediumFloor = presenceMediumFloor,
            largeFloor = presenceLargeFloor,
        )
    }

    /** The pair's p-value after the two checks of issue #27 (mirrors Swift `robustP`). Both can only make it
     *  larger, so together they can only remove findings.
     *    1. Weekday: weekdays are compared with weekdays and weekend days with weekend days (inside the same
     *       cycle phase); the association has to be there too: same direction, at least the medium effect, p
     *       at most [weekdayCheckMaxP]. If it is not, or if nothing can be compared that way: p = 1.
     *    2. Day-to-day dependence: [CorrelationStats.varianceInflation].
     *  [values]: the target on every day (severity, or 1/0 for logged); `null` leaves the day out. */
    private fun robustP(p: Double, pair: PairContext, values: Array<Double?>, effect: Double, floor: Double): Double {
        // Above the loosest false-discovery rate the pair cannot be shown anyway.
        if (p > emergingQ) return p

        val present = List(2 * pair.strataCount) { mutableListOf<Double>() }
        val absent = List(2 * pair.strataCount) { mutableListOf<Double>() }
        val hasPresent = BooleanArray(pair.strataCount)
        val hasAbsent = BooleanArray(pair.strataCount)
        for (index in pair.states.indices) {
            val value = values[index] ?: continue
            val stratum = pair.strata[index]
            val cell = 2 * stratum + (if (pair.isWeekend[index]) 1 else 0)
            when (pair.states[index]) {
                FactorState.PRESENT -> { present[cell].add(value); hasPresent[stratum] = true }
                FactorState.ABSENT -> { absent[cell].add(value); hasAbsent[stratum] = true }
                FactorState.UNOBSERVED -> {}
            }
        }
        val cells = present.indices.map { CorrelationStats.RankStratum(present[it], absent[it]) }
        val within = CorrelationStats.stratifiedRanks(cells) ?: return 1.0
        if (within.delta * effect <= 0 || abs(within.delta) < floor) return 1.0
        if (CorrelationStats.stratifiedRankP(cells) > weekdayCheckMaxP) return 1.0

        // The compared days, in calendar order: observed, in a stratum that holds both groups.
        val days = mutableListOf<CorrelationStats.PairedDay>()
        for (index in pair.states.indices) {
            val stratum = pair.strata[index]
            val value = values[index] ?: continue
            if (pair.states[index] == FactorState.UNOBSERVED || !hasPresent[stratum] || !hasAbsent[stratum]) continue
            days.add(
                CorrelationStats.PairedDay(
                    stratum = stratum, level = pair.phaseLevels[index], dayNumber = pair.dayNumbers[index],
                    isPresent = pair.states[index] == FactorState.PRESENT, value = value,
                ),
            )
        }
        val inflation = CorrelationStats.varianceInflation(days, pair.strataCount)
        if (inflation <= 1.0) return p
        val ranks = CorrelationStats.stratifiedRanks(
            List(pair.strataCount) { k ->
                CorrelationStats.RankStratum(present[2 * k] + present[2 * k + 1], absent[2 * k] + absent[2 * k + 1])
            },
        ) ?: return p
        return maxOf(p, CorrelationStats.dependentRankP(ranks, inflation))
    }

    /** Pair-level floor (single source of truth) + per-group minimum. A pair that clears BOTH is tested;
     *  otherwise it is dropped BEFORE emitting (self-gating — it never reaches the FDR/confidence step). */
    private fun passesSampleFloor(pairedDays: Int, present: Int, absent: Int): Boolean =
        pairedDays >= correlationMinSample &&
            present >= Factor.perGroupMinimum &&
            absent >= Factor.perGroupMinimum

    // MARK: - Phase 11 direction recovery (INST-05, D-03; RESEARCH Pattern 2 "Direction semantics").

    /** PACKAGE-INTERNAL typed association direction for a surviving correlation candidate, recovered from the
     *  SIGNED effect (RESEARCH Pattern 2 Option A). `RecommendationsEngine` (plan 07) re-frames this typed
     *  value into direction-aware copy — it is NEVER inferred from the audited public correlation copy. */
    enum class RecommendationDirection {
        /** The factor's present-group fares BETTER (lower symptom severity, or the symptom logged LESS often). */
        BENEFICIAL,

        /** The factor's present-group fares WORSE (higher symptom severity, or the symptom logged MORE often). */
        AGGRAVATING,
    }

    /** PACKAGE-INTERNAL typed survivor the recommendation engine consumes (RESEARCH Pattern 2 Option A).
     *  Carries the same identity/evidence fields the emitted `.correlation` Insight does, PLUS the typed
     *  `direction`. A [CorrelationFinding] exists iff the matching `.correlation` Insight exists (same shared
     *  `scoredSurvivors` pipeline), with identical `signalKey`/`confidence`/`pairedDays`. */
    data class CorrelationFinding(
        val signalKey: String,
        val factorLabel: String,
        val targetLabel: String,
        val confidence: InsightConfidence,
        val pairedDays: Int,
        val effectMagnitude: Double,
        val direction: RecommendationDirection,
        /** `true` when the finding is about HOW OFTEN the target was logged (the presence arm), `false`
         *  when it is about how strong it was. The recommendation wording follows it (issue #24). */
        val isPresence: Boolean = false,
        /** How many days before the target day the factor was logged (issue #26). The recommendation copy
         *  and the flare card speak about the same day, so they use the findings with `0` only. */
        val lagDays: Int = 0,
    )

    // MARK: - Per-day target arrays (GitHub issue #29).

    /** The target side of every pair, read from the snapshots once. All arrays run parallel to the
     *  de-duplicated, day-sorted snapshot list. */
    internal class DayTable(snapshots: List<DaySnapshot>, suppression: Suppression = Suppression.none) {
        /** The day's severity for a symptom (the max, when the day carries the symptom more than once),
         *  `null` when it was not logged with a severity. Only symptoms with a severity have a column. */
        val severity: Map<SymptomType, Array<Double?>>

        /** Whether the symptom was logged that day. Only symptoms logged at least once have a column. */
        val logged: Map<SymptomType, BooleanArray>

        /** Whether bleeding was logged that day. */
        val bleeding: BooleanArray = BooleanArray(snapshots.size) { snapshots[it].flow != null }

        /** `false` on a suppressed day: the day is left out of the bleeding target (issue #28). */
        val bleedingObserved: BooleanArray =
            BooleanArray(snapshots.size) { suppression.isEmpty || !suppression.contains(snapshots[it].day) }

        /** An all-`false` column, for a symptom that was never logged. */
        val neverLogged: BooleanArray = BooleanArray(snapshots.size)

        init {
            val severity = HashMap<SymptomType, Array<Double?>>()
            val logged = HashMap<SymptomType, BooleanArray>()
            snapshots.forEachIndexed { index, snap ->
                for (point in snap.symptoms) {
                    logged.getOrPut(point.type) { BooleanArray(snapshots.size) }[index] = true
                    val s = point.severity ?: continue
                    val column = severity.getOrPut(point.type) { arrayOfNulls(snapshots.size) }
                    val value = s.toDouble()
                    column[index] = maxOf(column[index] ?: value, value)
                }
            }
            this.severity = severity
            this.logged = logged
        }
    }

    // MARK: - Candidate value types.

    /** Which arm produced a candidate (carries the human-readable effect for the copy). */
    private sealed interface Arm {
        data class Severity(val meanDiff: Double) : Arm
        data class Presence(val riskRatio: Double?) : Arm

        /** The typed association direction (RESEARCH Pattern 2 "Direction semantics"):
         *  - SEVERITY arm: `BENEFICIAL` when `meanDiff < 0` (present-group has LOWER severity), `AGGRAVATING`
         *    when higher. A `0`/non-finite diff defaults to `AGGRAVATING` (the conservative read).
         *  - PRESENCE arm: `AGGRAVATING` when `riskRatio > 1` (target logged MORE often on factor-present days);
         *    `BENEFICIAL` when `< 1`. A `null`/non-finite ratio defaults to `AGGRAVATING` (conservative). */
        val direction: RecommendationDirection
            get() = when (this) {
                is Severity -> if (meanDiff.isFinite() && meanDiff < 0) RecommendationDirection.BENEFICIAL else RecommendationDirection.AGGRAVATING
                is Presence -> {
                    val rr = riskRatio
                    if (rr == null || !rr.isFinite()) RecommendationDirection.AGGRAVATING
                    else if (rr < 1) RecommendationDirection.BENEFICIAL else RecommendationDirection.AGGRAVATING
                }
            }
    }

    /** A tested pair that cleared the sample floor, awaiting FDR + confidence. `effectMagnitude` is |δ|
     *  (severity) or |RD| (presence); `pValue` feeds the single BH-FDR pass. */
    private data class Candidate(
        val signalKey: String,
        /** `Factor.key`, without the lag. */
        val factorKey: String,
        /** `symptom.<raw>` or `bleeding`. */
        val targetKey: String,
        /** Days between the factor and the target day (0, 1 or 2). */
        val lag: Int,
        /** `true` when more than one cycle-phase stratum was compared. */
        val withinPhase: Boolean,
        val factorLabel: String,
        val targetLabel: String,
        val arm: Arm,
        val effectMagnitude: Double,
        val pairedDays: Int,
        val pValue: Double,
        val mediumFloor: Double,
        val largeFloor: Double,
    ) {
        /** The EARLY-pattern card (issue #25): says what was seen, on how many days, that it may fade, and
         *  how many more days give a firmer picture. Lowest confidence; its own signal key, so dismissing
         *  the early card does not hide a later gated finding. */
        fun makeEmergingInsight(): Insight {
            val target = targetLabel.lowercase()
            // Already in the current language (as `factorLabel` is), so it serves both sides of `loc`.
            val whenLogged = LagCopy.whenLogged(lag, factorLabel)
            val headline = when (val a = arm) {
                is Arm.Severity ->
                    if (a.meanDiff.isFinite() && a.meanDiff < 0) {
                        loc(
                            "Early pattern: lower $target severity $whenLogged",
                            "Frühes Muster: $targetLabel \u2013 niedrigere Stärke $whenLogged",
                        )
                    } else {
                        loc(
                            "Early pattern: higher $target severity $whenLogged",
                            "Frühes Muster: $targetLabel \u2013 höhere Stärke $whenLogged",
                        )
                    }
                is Arm.Presence ->
                    if (a.direction == RecommendationDirection.BENEFICIAL) {
                        loc(
                            "Early pattern: $target logged less often $whenLogged",
                            "Frühes Muster: $targetLabel seltener eingetragen $whenLogged",
                        )
                    } else {
                        loc(
                            "Early pattern: $target logged more often $whenLogged",
                            "Frühes Muster: $targetLabel öfter eingetragen $whenLogged",
                        )
                    }
            }
            val remaining = firmerPictureDays - pairedDays
            var detail = loc(
                "Based on $pairedDays observed days so far \u2014 too few to be sure, and it may fade as you log more.",
                "Bisher $pairedDays beobachtete Tage \u2013 zu wenige für ein sicheres Bild; das Muster kann sich mit weiteren Einträgen wieder auflösen.",
            )
            if (remaining == 1) {
                detail += loc(
                    " One more observed day gives a firmer picture.",
                    " Mit einem weiteren beobachteten Tag wird das Bild klarer.",
                )
            } else if (remaining > 1) {
                detail += loc(
                    " About $remaining more observed days give a firmer picture.",
                    " Mit etwa $remaining weiteren beobachteten Tagen wird das Bild klarer.",
                )
            }
            return Insight.derived(
                kind = InsightKind.CORRELATION,
                window = TrendWindow.ALL_TIME,
                signalKey = "emerging.$signalKey",
                headline = headline,
                detail = detail,
                confidence = InsightConfidence.LOW,
                points = emptyList(),
                sampleSize = pairedDays,
            )
        }
    }

    /** The words for WHEN the factor was logged, relative to the target day (issue #26). Descriptive only:
     *  "the day after you logged …" says what the log shows, not what the factor did. */
    private object LagCopy {
        fun whenLogged(lag: Int, factor: String): String = when (lag) {
            0 -> loc("on days you logged $factor", "an Tagen mit dem Eintrag ${quoted(factor)}")
            1 -> loc("the day after you logged $factor", "am Tag nach dem Eintrag ${quoted(factor)}")
            else -> loc("two days after you logged $factor", "zwei Tage nach dem Eintrag ${quoted(factor)}")
        }

        /** Appended to a headline that ends in the factor. */
        fun headlineSuffix(lag: Int): String = when (lag) {
            0 -> ""
            1 -> loc(" the day before", " am Vortag")
            else -> loc(" two days before", " zwei Tage zuvor")
        }

        /** The sentence added when the comparison was made within the estimated cycle phase (#27). */
        val withinPhase: String
            get() = loc(
                " Compared within the same estimated cycle phase.",
                " Verglichen wurde jeweils innerhalb derselben geschätzten Zyklusphase.",
            )
    }

    /** A candidate with its computed `InsightConfidence` (`NONE` ⇒ withheld, never emitted). */
    private data class ScoredCandidate(val candidate: Candidate, val confidence: InsightConfidence) {

        /** Build the emitted `.correlation` Insight with hand-written NON-CAUSAL copy (D-12/Pitfall 3): ONLY
         *  "possibly associated with" / "logged … often"; NEVER trigger/cause/will/because/linked to/worsen/
         *  improve/reduce (mirrors CyclePhaseMapper's non-causal copy). */
        fun makeInsight(): Insight {
            val factorLabel = candidate.factorLabel
            val targetLabel = candidate.targetLabel
            val lag = candidate.lag
            val suffix = LagCopy.headlineSuffix(lag)
            val headline: String
            var detail: String

            when (val arm = candidate.arm) {
                is Arm.Severity -> {
                    // The sentence follows the SIGN of the difference: the gate passes on the size of the
                    // effect, so a finding can just as well be "lower on those days".
                    val lower = arm.meanDiff.isFinite() && arm.meanDiff < 0
                    val points = abs(arm.meanDiff).roundedAwayFromZero()
                    val amount = if (points >= 1) {
                        val pointWord = if (points == 1.0) "point" else "points"
                        val dePointWord = if (points == 1.0) "Punkt" else "Punkte"
                        if (lower) loc("~${points.toInt()} $pointWord lower", "etwa ${points.toInt()} $dePointWord niedriger")
                        else loc("~${points.toInt()} $pointWord higher", "etwa ${points.toInt()} $dePointWord höher")
                    } else {
                        // A consistent but small difference: never print "~0 points".
                        if (lower) loc("slightly lower", "etwas niedriger")
                        else loc("slightly higher", "etwas höher")
                    }
                    headline = if (lower) {
                        loc(
                            "Lower ${targetLabel.lowercase()} severity possibly associated with logging $factorLabel$suffix",
                            "$targetLabel: niedrigere Stärke \u2013 möglicher Zusammenhang mit dem Eintrag ${quoted(factorLabel)}$suffix",
                        )
                    } else {
                        loc(
                            "Higher ${targetLabel.lowercase()} severity possibly associated with logging $factorLabel$suffix",
                            "$targetLabel: höhere Stärke \u2013 möglicher Zusammenhang mit dem Eintrag ${quoted(factorLabel)}$suffix",
                        )
                    }
                    // Issue #27: this arm only knows the days the symptom was logged with a severity, and
                    // the sentence says so instead of comparing with "other observed days".
                    val whenEN: String
                    val whenDE: String
                    when (lag) {
                        0 -> {
                            whenEN = "on the days you also logged $factorLabel"
                            whenDE = "wenn am selben Tag auch ${quoted(factorLabel)} eingetragen war"
                        }
                        1 -> {
                            whenEN = "the day after you logged $factorLabel"
                            whenDE = "wenn am Vortag ${quoted(factorLabel)} eingetragen war"
                        }
                        else -> {
                            whenEN = "two days after you logged $factorLabel"
                            whenDE = "wenn zwei Tage zuvor ${quoted(factorLabel)} eingetragen war"
                        }
                    }
                    detail = loc(
                        "Among the days you logged ${targetLabel.lowercase()}, its severity averaged " +
                            "$amount $whenEN — a descriptive co-occurrence only.",
                        "An den Tagen, an denen du $targetLabel eingetragen hast, lag die Stärke im Schnitt " +
                            "$amount, $whenDE \u2013 eine reine Beschreibung des gemeinsamen Auftretens.",
                    )
                }

                is Arm.Presence -> {
                    val rr = arm.riskRatio
                    headline = loc(
                        "${targetLabel.capitalizedLikeSwift()} possibly associated with logging $factorLabel$suffix",
                        "$targetLabel \u2013 möglicher Zusammenhang mit dem Eintrag ${quoted(factorLabel)}$suffix",
                    )
                    // Where the sentence places the factor: same day, the day after, two days after.
                    val whenEN: String
                    val neverEN: String
                    val leadDE: String
                    when (lag) {
                        0 -> {
                            whenEN = "on the days you logged $factorLabel"
                            neverEN = "on any of the days you logged $factorLabel"
                            leadDE = "An Tagen mit dem Eintrag ${quoted(factorLabel)}"
                        }
                        1 -> {
                            whenEN = "the day after you logged $factorLabel"
                            neverEN = "on any of the days right after you logged $factorLabel"
                            leadDE = "Am Tag nach dem Eintrag ${quoted(factorLabel)}"
                        }
                        else -> {
                            whenEN = "two days after you logged $factorLabel"
                            neverEN = "on any of the days two days after you logged $factorLabel"
                            leadDE = "Zwei Tage nach dem Eintrag ${quoted(factorLabel)}"
                        }
                    }
                    if (rr != null && rr.isFinite() && rr == 0.0) {
                        // Never logged on the factor days: say exactly that.
                        detail = loc(
                            "You did not log ${targetLabel.lowercase()} $neverEN, " +
                                "across ${candidate.pairedDays} observed days — a descriptive co-occurrence only.",
                            "$leadDE hast du $targetLabel an keinem Tag eingetragen, " +
                                "über ${candidate.pairedDays} beobachtete Tage hinweg \u2013 eine reine Beschreibung des gemeinsamen Auftretens.",
                        )
                    } else {
                        val liftPhrase: String = if (rr != null && rr.isFinite()) {
                            val times = (rr * 10).roundedAwayFromZero() / 10
                            if (times > 0) loc("about ${formatLift(times)}× as often", "etwa ${formatLift(times)}-mal so oft")
                            else loc("far less often", "deutlich seltener")
                        } else {
                            // No finite ratio: it was not logged at all on the other observed days.
                            loc("more often", "öfter")
                        }
                        detail = loc(
                            "You logged ${targetLabel.lowercase()} $liftPhrase $whenEN, " +
                                "across ${candidate.pairedDays} observed days — a descriptive co-occurrence only.",
                            "$leadDE hast du $targetLabel $liftPhrase eingetragen, " +
                                "über ${candidate.pairedDays} beobachtete Tage hinweg \u2013 eine reine Beschreibung des gemeinsamen Auftretens.",
                        )
                    }
                }
            }
            if (candidate.withinPhase) detail += LagCopy.withinPhase

            return Insight.derived(
                kind = InsightKind.CORRELATION,
                window = TrendWindow.ALL_TIME,
                signalKey = candidate.signalKey,
                headline = headline,
                detail = detail,
                confidence = confidence,
                points = emptyList(),
                sampleSize = candidate.pairedDays,
            )
        }

        /** Phase 11 (INST-05, D-01): map this survivor to the typed [CorrelationFinding] the recommendation
         *  engine consumes. The `direction` is recovered from the candidate's `arm` (the SIGNED effect), NOT
         *  from the emitted copy. Identity/evidence fields are the SAME values [makeInsight] emits. */
        fun makeFinding(): CorrelationFinding = CorrelationFinding(
            signalKey = candidate.signalKey,
            factorLabel = candidate.factorLabel,
            targetLabel = candidate.targetLabel,
            confidence = confidence,
            pairedDays = candidate.pairedDays,
            effectMagnitude = candidate.effectMagnitude,
            direction = candidate.arm.direction,
            isPresence = candidate.arm is Arm.Presence,
            lagDays = candidate.lag,
        )

        private fun formatLift(value: Double): String =
            if (value == value.roundedAwayFromZero()) value.toInt().toString()
            else TrendsEngine.format(value)
    }
}

/** Mirror of Foundation `String.capitalized`: title-case the first letter after any non-letter, lowercase
 *  the rest. ASCII-faithful for the label vocabulary (symptom display names + "bleeding"). */
private fun String.capitalizedLikeSwift(): String {
    val sb = StringBuilder(length)
    var atWordStart = true
    for (ch in this) {
        if (ch.isLetter()) {
            sb.append(if (atWordStart) ch.uppercaseChar() else ch.lowercaseChar())
            atWordStart = false
        } else {
            sb.append(ch)
            atWordStart = true
        }
    }
    return sb.toString()
}
