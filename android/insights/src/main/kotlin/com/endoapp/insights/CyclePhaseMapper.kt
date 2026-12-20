// EndoInsights (:insights) — the estimated cycle-phase mapper.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/CyclePhaseMapper.swift` (INST-02 / SC1).
// Pure-JVM (no android./androidx.; `java.time.LocalDate` only — the BoundaryLint is the proof). Ports
// `CycleMath`'s derived-cycle math VERBATIM (D-17 mandates identical math — do NOT "improve" it) into the
// Kotlin idiom: Swift's `enum` namespace → a Kotlin `object`; per Pattern 2 the injected `Calendar` is
// DROPPED and `today` is a `LocalDate`; `startOfDay` is a no-op (LocalDate is already a day). Same inputs
// + same injected `today` → an equal `List<Insight>`.
//
// HONESTY — the deliverable IS the omission (the #1 endo pitfall, SC1):
//   • suppressed   → a suppressed day is never a period day and lies in no phase window; a history that is
//                    suppressed throughout returns [] (issue #28: periods, not one global switch).
//   • < 2 cycles   → return [] (no phantom phase from a single bleed).
//   • spread > 9   → return [] (irregular: the cycle is too unstable to estimate phases, D-03).
//   • confidence   → caps at MEDIUM, NEVER HIGH — a phase window is an estimate even at best (D-02).
//   • copy         → descriptive, non-causal ("tended to co-occur with") — never trigger/causes/will/because.
package com.endoapp.insights

import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Pure estimated-cycle-phase mapper. No store, no UI, no I/O, no logging — value-in/value-out. */
object CyclePhaseMapper {

    /** The single public entry point (mirrors `CycleMath.summarize` / `TrendsEngine.trends`). */
    fun insights(from: List<DaySnapshot>, asOf: LocalDate): List<Insight> = insights(from, asOf, null)

    internal fun insights(from: List<DaySnapshot>, asOf: LocalDate, suppression: Suppression?): List<Insight> {
        // Suppressed / under-sampled / irregular → no model → emit NOTHING (SC1, D-03).
        val model = cycleModel(from, suppression) ?: return emptyList()

        // Label every in-range snapshot day with its phase, then emit one descriptive insight per
        // (phase, symptom) with a logged co-occurrence.
        return associations(from, windows = model.windows, confidence = model.confidence)
    }

    // MARK: - The one cycle derivation shared by every engine (mirrors Swift `cycleModel`).

    /** Estimated phase windows for EVERY recorded cycle plus the confidence of the estimate. */
    data class CycleModel(val windows: List<PhaseWindow>, val confidence: InsightConfidence)

    /** Unlogged days INSIDE a period that do not split it into two periods (a forgotten day or two). */
    const val bridgeableGapDays = 2

    /** A bleeding run that starts fewer than this many days after the previous period start is bleeding
     *  between periods, not a new cycle. Deliberately low so genuinely short cycles still count. */
    const val minimumCycleLength = 15

    /** Cycle length and regularity are judged on the most recent cycles only: one odd cycle long ago
     *  must not switch the phases off for good. */
    const val recentCycleCount = 6

    /** A completed cycle whose length is further than this from the median is left unlabelled (most
     *  often a period that was never logged). Same bound as the regularity gate in `phaseConfidence`. */
    const val maxLengthDeviation = 9

    /** Derive the phase windows from the snapshots, or `null` when no honest estimate exists: fewer than
     *  2 complete natural cycles, recent cycles too irregular (spread > 9, D-03), or no cycle long enough
     *  to split into four non-overlapping windows.
     *
     *  COMPLETED cycles use their ACTUAL length (ovulation is anchored 14 days before the next recorded
     *  start); the CURRENT cycle uses the median length, as an estimate.
     *
     *  SUPPRESSION (issue #28) is a set of periods, not one switch over all history:
     *    - bleeding on a suppressed day is not a period day (withdrawal or breakthrough bleeding is not a cycle);
     *    - a gap between two period starts that has a suppressed day in it is not a cycle: it gets no
     *      windows and does not count toward the cycle length or the regularity;
     *    - the current cycle is estimated only when no suppressed day lies on or after its start.
     *  A history that is suppressed throughout therefore still yields `null`, and the natural cycles before
     *  or after a suppression period keep their phases. */
    fun cycleModel(snapshots: List<DaySnapshot>): CycleModel? = cycleModel(snapshots, null)

    internal fun cycleModel(snapshots: List<DaySnapshot>, explicit: Suppression?): CycleModel? {
        val suppression = Suppression.resolve(explicit, snapshots)
        val natural = if (suppression.isEmpty) snapshots else snapshots.filter { !suppression.contains(it.day) }

        val flowDays = natural.filter { it.flow != null && it.flow != FlowIntensity.SPOTTING }.map { it.day }
        val spottingDays = natural.filter { it.flow == FlowIntensity.SPOTTING }.map { it.day }
        val runs = periods(flowDays = flowDays, spottingDays = spottingDays)
        val starts = runs.mapNotNull { it.firstOrNull() }
        val allGaps = consecutiveGaps(starts)
        // A gap is a natural cycle only when no suppressed day lies between its two starts.
        val isNaturalCycle = allGaps.indices.map { index -> !suppression.intersects(starts[index], starts[index + 1]) }
        val naturalGaps = allGaps.indices.filter { isNaturalCycle[it] }.map { allGaps[it] }
        val gaps = naturalGaps.takeLast(recentCycleCount)

        val lastStart = starts.lastOrNull()
        val lastRun = runs.lastOrNull()
        if (gaps.size < 2 || lastStart == null || lastRun == null) return null
        val median = medianInt(gaps)
        val spread = spread(gaps)
        val confidence = phaseConfidence(cycleCount = gaps.size, spread = spread) ?: return null

        val windows = mutableListOf<PhaseWindow>()
        for (index in allGaps.indices) {
            if (!isNaturalCycle[index]) continue
            if (kotlin.math.abs(allGaps[index] - median) > maxLengthDeviation) continue
            windows += phaseWindows(start = starts[index], run = runs[index], nextStart = starts[index + 1], spread = spread)
        }
        // No current-cycle estimate once suppression has begun on or after the last period start.
        if (!suppression.anyOnOrAfter(lastStart)) {
            windows += phaseWindows(lastStart = lastStart, lastRun = lastRun, median = median, spread = spread)
        }

        if (windows.isEmpty()) return null
        return CycleModel(windows = windows, confidence = confidence)
    }

    // MARK: - Period detection.

    /** Group bleeding days into periods, ascending by start.
     *    - Days at most `bridgeableGapDays` unlogged days apart belong to the same period.
     *    - Spotting can extend a period but never is one: a run of spotting only is dropped, and a period
     *      starts on its first day of actual flow.
     *    - A run starting fewer than `minimumCycleLength` days after the previous period start is dropped
     *      (bleeding between periods). */
    fun periods(flowDays: List<LocalDate>, spottingDays: List<LocalDate>): List<List<LocalDate>> {
        val flow = flowDays.toSet()
        val all = (flow + spottingDays).toSortedSet().toList()
        if (all.isEmpty()) return emptyList()

        val raw = mutableListOf<List<LocalDate>>()
        var current = mutableListOf(all[0])
        for (d in all.drop(1)) {
            if (ChronoUnit.DAYS.between(current.last(), d).toInt() <= bridgeableGapDays + 1) {
                current.add(d)
            } else {
                raw.add(current)
                current = mutableListOf(d)
            }
        }
        raw.add(current)

        val kept = mutableListOf<List<LocalDate>>()
        for (run in raw) {
            val trimmed = run.dropWhile { it !in flow } // start on actual flow
            val start = trimmed.firstOrNull() ?: continue // spotting only → not a period
            val previousStart = kept.lastOrNull()?.firstOrNull()
            if (previousStart != null && ChronoUnit.DAYS.between(previousStart, start).toInt() < minimumCycleLength) continue
            kept.add(trimmed)
        }
        return kept
    }

    /** Day gaps between consecutive period-start dates. `[]` for fewer than two starts. */
    fun consecutiveGaps(starts: List<LocalDate>): List<Int> {
        if (starts.size < 2) return emptyList()
        return starts.zipWithNext { a, b -> ChronoUnit.DAYS.between(a, b).toInt() }
    }

    /** Median of integer gaps (sort + middle; mean of the two middles for an even count). */
    fun medianInt(values: List<Int>): Int {
        if (values.isEmpty()) return 0
        val s = values.sorted()
        val mid = s.size / 2
        if (s.size % 2 == 1) return s[mid]
        return (s[mid - 1] + s[mid]) / 2
    }

    /** Regularity measure: the spread (max − min) of the gaps. 0 → perfectly regular. */
    fun spread(values: List<Int>): Int {
        val lo = values.minOrNull() ?: return 0
        val hi = values.maxOrNull() ?: return 0
        return hi - lo
    }

    // MARK: - Phase confidence (A2 — caps at MEDIUM, NEVER HIGH; null = too irregular → no phases).

    /** More cycles + lower spread → higher confidence, but CAPPED at MEDIUM because a phase window is an
     *  estimate even at best (D-01/D-02). Returning `null` is the explicit "too irregular, omit mapping"
     *  decision (the irregular gate, D-03):
     *    - `(c ≥ 3 && spread ≤ 3)` → MEDIUM  (a tight, multi-cycle history)
     *    - `(spread ≤ 9)`          → LOW     (a usable but looser estimate)
     *    - else                    → null    (spread > 9 → irregular → NO phases) */
    fun phaseConfidence(cycleCount: Int, spread: Int): InsightConfidence? = when {
        cycleCount >= 3 && spread <= 3 -> InsightConfidence.MEDIUM
        spread <= 9 -> InsightConfidence.LOW
        else -> null
    }

    // MARK: - Estimated phase windows (DST-safe day math — never epoch arithmetic).

    /** A day range a phase covers (inclusive lower, inclusive upper). */
    data class PhaseWindow(
        val phase: CyclePhase,
        val lower: LocalDate,
        val upper: LocalDate,
    )

    /** The four estimated phase windows for the CURRENT cycle, relative to the last period start `S`,
     *  median cycle length `M`, and an ovulation `band = max(2, spread / 2)` that WIDENS with irregularity
     *  (D-02 "wide uncertainty band"). Ovulation is anchored 14 days BEFORE the next predicted start
     *  `S + M` (the luteal phase is the biologically stable ~14-day anchor, A7). */
    fun phaseWindows(lastStart: LocalDate, lastRun: List<LocalDate>, median: Int, spread: Int): List<PhaseWindow> =
        phaseWindows(start = lastStart, run = lastRun, nextStart = lastStart.plusDays(median.toLong()), spread = spread)

    /** The four phase windows of ONE cycle that runs from `start` up to (not including) `nextStart`. For a
     *  completed cycle `nextStart` is the next RECORDED period start; for the current cycle it is the
     *  predicted one. Returns `[]` when the cycle is too short to split without overlap (WR-05). */
    fun phaseWindows(start: LocalDate, run: List<LocalDate>, nextStart: LocalDate, spread: Int): List<PhaseWindow> {
        val s0 = start
        val band = maxOf(2, spread / 2)

        fun add(days: Int, to: LocalDate): LocalDate = to.plusDays(days.toLong())

        // The menstrual window is the actual recorded run (honest — not a fixed count).
        val bleedEnd = run.maxOrNull() ?: s0

        val ovCenter = add(-14, nextStart) // S + M - 14
        val ovLower = add(-band, ovCenter) // S + M - 14 - band
        val ovUpper = add(band, ovCenter) // S + M - 14 + band

        // follicular starts the day AFTER bleeding ends; ends the day BEFORE the ovulation band.
        val folLower = add(1, bleedEnd)
        val folUpper = add(-1, ovLower)
        // luteal starts the day AFTER the ovulation band; ends the day BEFORE the next predicted start.
        val lutLower = add(1, ovUpper)
        val lutUpper = add(-1, nextStart)

        val windows = mutableListOf(
            PhaseWindow(phase = CyclePhase.MENSTRUAL, lower = s0, upper = bleedEnd),
            PhaseWindow(phase = CyclePhase.OVULATORY, lower = ovLower, upper = ovUpper),
        )
        // Guard against degenerate (inverted) follicular/luteal ranges for very short cycles.
        if (folLower <= folUpper) windows.add(PhaseWindow(phase = CyclePhase.FOLLICULAR, lower = folLower, upper = folUpper))
        if (lutLower <= lutUpper) windows.add(PhaseWindow(phase = CyclePhase.LUTEAL, lower = lutLower, upper = lutUpper))

        // WR-05: overlap resolution must be EXPLICIT and order-INDEPENDENT. If ANY constructed window pair
        // overlaps, the cycle is too short to phase-map honestly: return [] (consistent with the irregular
        // short-circuit, D-03), rather than silently mis-attributing days.
        if (windowsOverlap(windows)) return emptyList()
        return windows
    }

    /** True if ANY two of the constructed phase windows share a day (inclusive ranges). Order-independent —
     *  it compares every unordered pair, so it does not depend on array insertion order (WR-05). */
    fun windowsOverlap(windows: List<PhaseWindow>): Boolean {
        for (i in windows.indices) {
            for (j in windows.indices) {
                if (j <= i) continue
                // Inclusive ranges overlap iff each starts on or before the other's end.
                if (windows[i].lower <= windows[j].upper && windows[j].lower <= windows[i].upper) {
                    return true
                }
            }
        }
        return false
    }

    /** The estimated phase a calendar day falls in, or `null` if it is outside every cycle's windows.
     *  Windows never overlap: within a cycle by `phaseWindows` (WR-05), across cycles because a cycle's last
     *  window ends the day before the next recorded start. So `first` is unambiguous here. */
    fun phase(day: LocalDate, windows: List<PhaseWindow>): CyclePhase? {
        return windows.firstOrNull { it.lower <= day && day <= it.upper }?.phase
    }

    // MARK: - Per-(phase, symptom) descriptive association emission (non-causal copy, D-08/D-16).

    /** Label each in-range snapshot day with its phase, then emit ONE descriptive `CYCLE_PHASE` Insight
     *  per (phase, symptom) with a logged co-occurrence. Copy is NON-CAUSAL — "tended to co-occur with" —
     *  never trigger/causes/will/because. Output is deterministic (sorted by phase then symptom). */
    fun associations(snapshots: List<DaySnapshot>, windows: List<PhaseWindow>, confidence: InsightConfidence): List<Insight> {
        // Per-phase: total in-phase days, and per-symptom co-occurrence counts.
        val dayCount = mutableMapOf<CyclePhase, Int>()
        val symptomCount = mutableMapOf<CyclePhase, MutableMap<SymptomType, Int>>()

        for (snap in snapshots) {
            val phase = phase(snap.day, windows) ?: continue
            dayCount[phase] = (dayCount[phase] ?: 0) + 1
            for (symptom in snap.symptoms.map { it.type }.toSet()) {
                val perPhase = symptomCount.getOrPut(phase) { mutableMapOf() }
                perPhase[symptom] = (perPhase[symptom] ?: 0) + 1
            }
        }

        val labelledDays = dayCount.values.sum()

        val out = mutableListOf<Insight>()
        for (phase in CyclePhase.entries) { // deterministic phase order
            val totalDays = dayCount[phase] ?: 0
            val counts = symptomCount[phase]
            if (totalDays <= 0 || counts == null) continue
            val otherDays = labelledDays - totalDays
            // Deterministic symptom order.
            for (type in counts.keys.sortedBy { it.raw }) {
                val logged = counts[type] ?: 0
                // Issue #27: a symptom logged on most days "co-occurred" with EVERY phase. The phase is now
                // compared with the user's other estimated cycle days: it is named only when the symptom
                // was logged clearly MORE often in it than on those other days, and both sides rest on
                // enough days.
                val loggedElsewhere = CyclePhase.entries.filter { it != phase }.sumOf { symptomCount[it]?.get(type) ?: 0 }
                if (logged < minLoggedInPhase || totalDays < minPhaseDays || otherDays < minPhaseDays) continue
                val inRate = logged.toDouble() / totalDays.toDouble()
                val outRate = loggedElsewhere.toDouble() / otherDays.toDouble()
                if (inRate - outRate < minRateDifference) continue
                val label = displayName(type)
                val phaseLabel = phaseName(phase)
                out.add(
                    Insight.derived(
                        kind = InsightKind.CYCLE_PHASE,
                        window = TrendWindow.ALL_TIME,
                        signalKey = "cyclePhase.${phase.raw}.symptom.${type.raw}",
                        // Descriptive + non-causal: a logged co-occurrence count only. The copy avoids the
                        // forbidden causal substrings ("cause" ⊂ "because") — a plain co-occurrence.
                        headline = loc(
                            "$label tended to co-occur with your $phaseLabel phase",
                            "$label trat häufig zusammen mit deiner $phaseLabel auf",
                        ),
                        detail = loc(
                            "$label was logged on $logged of $totalDays of your estimated $phaseLabel-phase days, compared with $loggedElsewhere of $otherDays other estimated cycle days — a descriptive co-occurrence only.",
                            "$label wurde an $logged von $totalDays Tagen deiner geschätzten $phaseLabel eingetragen, im Vergleich zu $loggedElsewhere von $otherDays anderen geschätzten Zyklustagen \u2013 eine reine Beschreibung des gemeinsamen Auftretens.",
                        ),
                        confidence = confidence,
                        points = emptyList(),
                        sampleSize = logged,
                    ),
                )
            }
        }
        return out
    }

    // MARK: - The gate of a phase association (GitHub issue #27).

    /** The symptom has to be logged on at least this many days of the phase. */
    const val minLoggedInPhase = 3

    /** The phase, and the user's other estimated cycle days, each need at least this many logged days. */
    const val minPhaseDays = 5

    /** The share of in-phase days with the symptom has to exceed the share on the other estimated cycle
     *  days by at least this much (the same size the correlation engine calls a medium difference). */
    const val minRateDifference = 0.20

    // MARK: - Labels (package-local; mirrors TrendsEngine.displayName).

    fun displayName(type: SymptomType): String = when (type) {
        SymptomType.PELVIC_PAIN -> loc("Pelvic pain", "Unterleibsschmerzen")
        SymptomType.DYSMENORRHEA -> loc("Period pain", "Periodenschmerzen")
        SymptomType.DYSPAREUNIA -> loc("Painful sex", "Schmerzen beim Sex")
        SymptomType.GI_ENDO_BELLY -> loc("Endo belly / GI", "Endo-Bauch / Verdauung")
        SymptomType.URINARY -> loc("Urinary symptoms", "Blasenbeschwerden")
        SymptomType.FATIGUE -> loc("Fatigue", "Erschöpfung")
        SymptomType.BRAIN_FOG -> loc("Brain fog", "Gehirnnebel")
        SymptomType.LOW_MOOD -> loc("Low mood", "Gedrückte Stimmung")
        SymptomType.HEADACHE -> loc("Headache", "Kopfschmerzen")
        SymptomType.BACK_LEG_PAIN -> loc("Back / leg pain", "Rücken- / Beinschmerzen")
        SymptomType.OTHER -> loc("Other symptom", "Anderes Symptom")
    }

    fun phaseName(phase: CyclePhase): String = when (phase) {
        CyclePhase.MENSTRUAL -> loc("menstrual", "Menstruationsphase")
        CyclePhase.FOLLICULAR -> loc("follicular", "Follikelphase")
        CyclePhase.OVULATORY -> loc("ovulatory", "Ovulationsphase")
        CyclePhase.LUTEAL -> loc("luteal", "Lutealphase")
    }
}
