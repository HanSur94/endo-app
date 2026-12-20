// EndoInsights (:insights) — the flare early-warning producer.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/FlareEngine.swift` (Phase 12, Plan 02, INST-06 /
// D-01..D-08 / SC1 / V7). THE hardest, riskiest capability — conservative, biased toward SILENCE. A
// heuristic, ML-free, non-diagnostic flare early-warning derived from the user's OWN history: it COMPOSES
// three already-gated signals (a recent rising-severity spine, currently-active known triggers, proximity to
// a historically higher-symptom cycle phase) into a BOUNDED (<= MEDIUM), uncertainty-first confidence — and
// WITHHOLDS entirely when the evidence is insufficient. Pure-JVM (BoundaryLint is the proof). Per Pattern 2
// the injected Swift `Calendar` is DROPPED (LocalDate is day-identity; `startOfDay` is a no-op).
//
// COMPOSE, NEVER RE-DERIVE (D-01/D-02): the engine consumes `TrendsEngine` (rising severity),
// `CorrelationEngine.scoredCandidates` (active triggers), and `CyclePhaseMapper.phaseWindows` (cycle-phase
// proximity) — it runs NO raw statistics of its own. The rising-severity spine is REQUIRED: no recent rise →
// NO warning (silence is honest). Active triggers and cycle-phase proximity can only RAISE the confidence one
// notch each on top of an existing rising spine — they can NEVER start a warning alone.
//
// BIAS TO WITHHOLD (D-03/D-05): a suppressed / flat / insufficient user yields ZERO flare warning (or, on the
// A3 cusp — a real recent rise but sub-21-day evidence — ONE honest "not enough data yet" notice). The
// confidence is CAPPED at MEDIUM (NEVER HIGH), floored at LOW; the warning is a words-only card. A flare
// warning is never alarmist/diagnostic/certain.
//
// SINGLE SOURCE OF TRUTH: the evidence floor reads [flareMinSample] — mirrors `HonestyGate.minSample(for:
// .flare) == 21`, which lands in 17-08. Until then this named constant is the single source of the flare
// floor (exactly one literal, to be replaced by the `HonestyGate` call once it is wired).
//
// STABLE SIGNALKEY (D-07): the warning's signalKey is the value/window-INDEPENDENT "flare.warning" with the
// `.allTime` window. The insufficiency notice shares the SAME signalKey (one flare signal); the typed
// `isInsufficiencyNotice` marker (NOT a signalKey suffix — WR-01) carries it past the gate floor.
//
// APP↔PACKAGE COPY MIRROR: the package CANNOT import the app (SC1), so the curated, calm, uncertainty-first
// copy lives HERE in a package-internal `FlareCopyText`, BYTE-IDENTICAL to the app's audited `FlareCopy`.
// `FlareDriftGuard` (public) forwards those strings for the Phase-18 byte-identity test. (The
// `ForbiddenTerms.alarmist` forwarder the Swift shim also exposes is deferred to 17-08.)
package com.endoapp.insights

import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Pure `.flare` early-warning producer. No store, no UI, no I/O, no logging — value-in / value-out. */
object FlareEngine {

    /** The evidence floor. WIRED (17-08) to `HonestyGate.minSample(FLARE)` — the ONE source of truth now
     *  that the gate exists (Pitfall 4 — the producer self-gates at the SAME floor the gate enforces, so
     *  the gate's min-sample backstop never re-drops a valid warning). */
    private val flareMinSample: Int = HonestyGate.minSample(InsightKind.FLARE)

    // MARK: - The single public entry point (mirrors RecommendationsEngine.recommendations, minus Calendar).

    /** Compose the three already-gated signals into AT MOST one bounded (<= MEDIUM), uncertainty-first
     *  `.flare` Insight — or, on the A3 cusp, one honest "not enough data yet" notice — biased toward
     *  WITHHOLDING. NO re-derived statistics (D-01); the rising-severity spine is REQUIRED. */
    fun flareWarning(from: List<DaySnapshot>, asOf: LocalDate): List<Insight> = flareWarning(from, asOf, null, null)

    internal fun flareWarning(
        from: List<DaySnapshot>,
        asOf: LocalDate,
        precomputed: List<CorrelationEngine.CorrelationFinding>?,
        explicit: Suppression?,
    ): List<Insight> {
        // 1. SUPPRESSION (issue #28) no longer removes the card. The rising-severity spine and the active
        //    factors are symptom signals and stay. Only the cycle signal is gated: a suppressed day lies in
        //    no phase window, so while the user is suppressed there is no "near a higher-symptom phase"
        //    notch (`cyclePhaseProximity` → false).
        val today0 = asOf // LocalDate is already day-identity — startOfDay is a no-op.
        val suppression = Suppression.resolve(explicit, from)

        // 2. SIGNAL A — the rising-severity spine (REQUIRED). Compose TrendsEngine helpers (never re-derive).
        //    No rising symptom → return [] (silence is honest, NOT an insufficiency notice).
        val rising = risingSeveritySignal(from, today0 = today0) ?: return emptyList()

        // 5. EVIDENCE FLOOR (D-05 / A3). The evidence is the rising signal's logged-severity day count over the
        //    recent window, gated against the SAME `flareMinSample == 21` the gate enforces. Below the floor: a
        //    real recent rise but insufficient evidence → ONE honest "not enough data yet" notice, never a warning.
        val evidence = rising.loggedDays
        if (evidence < flareMinSample) return listOf(insufficiencyNotice(evidence = evidence))

        // 3. SIGNAL B — currently-active aggravating triggers (count only). Reuse CorrelationEngine.scoredCandidates.
        val activeTriggerCount = activeAggravatingTriggers(from, today0 = today0, precomputed = precomputed, suppression = suppression)

        // 4. SIGNAL C — cycle-phase proximity (boolean). Reuse CyclePhaseMapper.phaseWindows.
        val nearHigherPhase = cyclePhaseProximity(rising = rising, snapshots = from, today0 = today0, suppression = suppression)

        // 6. BOUNDED COMBINE (D-03): start at LOW (the rising spine exists), +1 notch per secondary signal, CAP
        //    at MEDIUM (NEVER HIGH), floor LOW (bias to withhold). Emit EXACTLY one .flare Insight.
        val confidence = boundedConfidence(activeTriggerCount = activeTriggerCount, nearHigherPhase = nearHigherPhase)
        if (confidence < InsightConfidence.LOW) return emptyList() // bias to withhold (defensive; LOW is the floor).

        val note = contributingNote(activeTriggerCount = activeTriggerCount, nearHigherPhase = nearHigherPhase)

        // Issue #23: say what a harder stretch is, and look back at how often this same pattern was
        // followed by one. A pattern that mostly was NOT followed by one is withheld.
        val threshold = hardDayThreshold(rising.symptom, from, upTo = today0)
        val record = if (threshold == null) null else trackRecord(from, today0 = today0)
        // A poor record withholds the card, with one exception: a rise clearly larger than every earlier
        // occasion that was NOT followed by a harder stretch. Those earlier occasions say little about a
        // rise of this size, so a real first rise is not swallowed by a few small chance ones.
        var largerThanMisses = false
        if (record != null && record.signals >= minScoredSignals &&
            record.held.toDouble() / record.signals < minHeldShare
        ) {
            val largestMiss = record.largestMissedRise ?: return emptyList()
            if (!(rising.rise > largestMiss + TrendsEngine.directionBand)) return emptyList()
            largerThanMisses = true
        }

        val extra = ArrayList<String>()
        if (threshold != null) extra.add(FlareCopyText.definition(TrendsEngine.displayName(rising.symptom), threshold))
        if (record != null) extra.add(FlareCopyText.trackRecord(record.signals, record.held))
        if (largerThanMisses) extra.add(FlareCopyText.largerThanMisses)
        return listOf(makeFlareInsight(confidence = confidence, evidence = evidence, contributing = note, extra = extra))
    }

    // MARK: - What a harder stretch is, and how often the pattern held (issue #23)

    /** A harder stretch: at least this many hard days … */
    const val hardDaysNeeded: Int = 2
    /** … within this many days after the pattern showed. */
    const val followUpDays: Int = 7
    /** The readings the personal level is taken from: this many days up to the day in question. */
    const val thresholdLookbackDays: Int = 90
    const val minThresholdReadings: Int = 14
    /** How far back the pattern is replayed. */
    const val backtestDays: Int = 365
    /** With at least this many earlier occurrences the card is withheld unless a harder stretch followed in at
     *  least [minHeldShare] of them. */
    const val minScoredSignals: Int = 3
    const val minHeldShare: Double = 0.5

    /** The severity a day has to EXCEED to count as hard: the nearest-rank 80th percentile of the symptom's
     *  readings in the 90 days up to and including [upTo]. Only readings up to that day are read, so a past
     *  day is judged by what was known then. `null` with too few readings. */
    internal fun hardDayThreshold(type: SymptomType, snapshots: List<DaySnapshot>, upTo: LocalDate): Int? {
        val readings = ArrayList<Int>()
        for (snap in snapshots) {
            val severity = snap.symptoms.firstOrNull { it.type == type }?.severity ?: continue
            val age = ChronoUnit.DAYS.between(snap.day, upTo).toInt()
            if (age < 0 || age >= thresholdLookbackDays) continue
            readings.add(severity)
        }
        if (readings.size < minThresholdReadings) return null
        readings.sort()
        val rank = (readings.size * 4 + 4) / 5 // nearest rank for 80%, in whole numbers
        return readings[(rank - 1).coerceIn(0, readings.size - 1)]
    }

    /** [signals]: earlier occurrences of the same pattern (days in a row, or less than a week apart, are
     *  one). [held]: how many of those were followed by a harder stretch. [largestMissedRise]: the largest
     *  rise (see [RisingSignal.rise]) among the occurrences that were NOT followed by one, or `null` when
     *  every occurrence was. */
    internal data class TrackRecord(val signals: Int, val held: Int, val largestMissedRise: Double? = null)

    /** Replay the rising-pattern check on every day of the past year that has a full week after it, each time
     *  with only the entries up to that day, and count how often a harder stretch followed. */
    internal fun trackRecord(snapshots: List<DaySnapshot>, today0: LocalDate): TrackRecord {
        val horizon = backtestDays + baselineDays + 2 * 7 + 30
        val byAge = ArrayList<Pair<Int, DaySnapshot>>()
        for (snap in snapshots) {
            val age = ChronoUnit.DAYS.between(snap.day, today0).toInt()
            if (age < 0 || age > horizon) continue
            byAge.add(age to snap)
        }
        var signals = 0
        var held = 0
        var largestMissedRise: Double? = null
        var runHeld = true          // whether the occurrence the current run belongs to was followed by one
        var lastShownAge: Int? = null
        for (age in backtestDays downTo followUpDays) {
            val day = today0.minusDays(age.toLong())
            val visible = byAge.filter { it.first >= age }.map { it.second }
            val rising = risingSeveritySignal(visible, today0 = day) ?: continue
            val threshold = hardDayThreshold(rising.symptom, visible, upTo = day) ?: continue
            // One occurrence per run: days on which the pattern keeps showing, or shows again within a week,
            // belong to the occurrence that began the run.
            val last = lastShownAge
            val continuesRun = last != null && last - age <= followUpDays
            lastShownAge = age
            if (continuesRun) {
                // The rise can keep growing during a run; the occurrence counts with its largest.
                if (!runHeld) largestMissedRise = maxOf(largestMissedRise ?: rising.rise, rising.rise)
                continue
            }
            signals += 1
            val hardDays = byAge.count { (entryAge, snap) ->
                entryAge < age && entryAge >= age - followUpDays &&
                    (snap.symptoms.firstOrNull { it.type == rising.symptom }?.severity ?: Int.MIN_VALUE) > threshold
            }
            runHeld = hardDays >= hardDaysNeeded
            if (runHeld) {
                held += 1
            } else {
                largestMissedRise = maxOf(largestMissedRise ?: rising.rise, rising.rise)
            }
        }
        return TrackRecord(signals = signals, held = held, largestMissedRise = largestMissedRise)
    }

    // MARK: - Signal A: the REQUIRED rising-severity spine (compose TrendsEngine, never re-derive).

    /** The dominant logged symptom whose RECENT severity is rising, with the evidence day-count it is based
     *  on. [rise]: severity points the recent week's mean lies above this person's usual weekly mean. */
    internal data class RisingSignal(val symptom: SymptomType, val loggedDays: Int, val rise: Double)

    internal fun risingSeveritySignal(snapshots: List<DaySnapshot>, today0: LocalDate): RisingSignal? {
        // The recent vs immediately-prior short windows (TrendsEngine's bucket math, composed verbatim).
        val recent7 = TrendsEngine.bucket(snapshots, window = TrendWindow.LAST7, endingAt = today0)
        val prior7 = TrendsEngine.priorBucket(snapshots, window = TrendWindow.LAST7, endingAt = today0) ?: return null
        // The wider recent window the evidence count is drawn from (substantial-history floor, D-02).
        val recent30 = TrendsEngine.bucket(snapshots, window = TrendWindow.LAST30, endingAt = today0)

        // Dominant symptom: most logged-severity days in the recent short bucket; tie → lowest rawValue.
        val typesLogged = recent7.flatMap { snap ->
            snap.symptoms.filter { it.severity != null }.map { it.type }
        }.toSet()
        if (typesLogged.isEmpty()) return null

        fun loggedSeverityDays(bucket: List<DaySnapshot>, type: SymptomType): Int =
            bucket.count { snap -> snap.symptoms.any { it.type == type && it.severity != null } }

        val dominant = typesLogged.sortedWith(
            compareByDescending<SymptomType> { loggedSeverityDays(recent7, it) }.thenBy { it.raw },
        ).first()

        // Rising iff the recent mean is meaningfully HIGHER than the prior mean (TrendsEngine.direction).
        val recentMean = TrendsEngine.meanSeverity(recent7, dominant) ?: return null
        val priorMean = TrendsEngine.meanSeverity(prior7, dominant)
        val dir = TrendsEngine.direction(recentMean = recentMean, priorMean = priorMean, window = TrendWindow.LAST7)
        if (dir != TrendsEngine.Direction.UP) return null

        // Issue #23: a mean over one or two readings is not a week. Both weeks need enough readings.
        if (loggedSeverityDays(recent7, dominant) < minWindowReadings ||
            loggedSeverityDays(prior7, dominant) < minWindowReadings
        ) return null

        // Issue #23: "higher than last week" happens all the time by chance. The recent week must also
        // stand clearly above this person's OWN usual week-to-week range.
        val range = personalRange(dominant, snapshots, today0) ?: return null
        if (!(recentMean > range.first + range.second)) return null

        return RisingSignal(
            symptom = dominant, loggedDays = loggedSeverityDays(recent30, dominant), rise = recentMean - range.first,
        )
    }

    // MARK: - Personal baseline (issue #23) — mirrors the Swift FlareEngine constants and rule.

    /** Readings a 7-day window needs before its mean is used. */
    const val minWindowReadings: Int = 4

    /** How far back the personal baseline looks, in days before the recent week. */
    const val baselineDays: Int = 90

    /** Earlier 7-day means needed before a baseline exists. Fewer → no warning. */
    const val minBaselineWindows: Int = 8

    /** The recent week must exceed the baseline mean by this many standard deviations of the earlier weekly
     *  means. Set with `FlareFalseAlarmTests`: at 3.0, steady data shows a warning in about 1 week in 20. */
    const val baselineDeviations: Double = 3.0

    /** `true` when [recentMean] is above the user's usual range of weekly means for [type]. The baseline is
     *  every 7-day mean ending between 7 and `7 + baselineDays` days ago with at least [minWindowReadings]
     *  readings. Without [minBaselineWindows] such means there is no baseline → `false` (no warning). */
    internal fun exceedsPersonalRange(
        recentMean: Double,
        type: SymptomType,
        snapshots: List<DaySnapshot>,
        today0: LocalDate,
    ): Boolean {
        val range = personalRange(type, snapshots, today0) ?: return false
        return recentMean > range.first + range.second
    }

    /** The user's usual weekly mean for [type] and the margin a week must exceed it by (mean to margin), or
     *  `null` when there is no baseline yet. */
    internal fun personalRange(type: SymptomType, snapshots: List<DaySnapshot>, today0: LocalDate): Pair<Double, Double>? {
        // Severity by "days ago" for this symptom (0 = today).
        val severityByAge = HashMap<Int, Double>()
        for (snap in snapshots) {
            val severity = snap.symptoms.firstOrNull { it.type == type }?.severity ?: continue
            val age = ChronoUnit.DAYS.between(snap.day, today0).toInt()
            if (age < 7 || age >= 7 + baselineDays + 7) continue
            severityByAge[age] = severity.toDouble()
        }
        val weeklyMeans = ArrayList<Double>()
        for (newest in 7 until 7 + baselineDays) {
            val readings = (newest until newest + 7).mapNotNull { severityByAge[it] }
            if (readings.size < minWindowReadings) continue
            weeklyMeans.add(readings.sum() / readings.size)
        }
        if (weeklyMeans.size < minBaselineWindows) return null
        val mean = weeklyMeans.sum() / weeklyMeans.size
        val variance = weeklyMeans.sumOf { (it - mean) * (it - mean) } / weeklyMeans.size
        // A perfectly flat history has no spread; the trend band is then the smallest step that counts.
        val margin = maxOf(baselineDeviations * Math.sqrt(variance), TrendsEngine.directionBand)
        return mean to margin
    }

    // MARK: - Signal B: currently-active aggravating triggers (reuse CorrelationEngine, never re-derive).

    /** The number of AGGRAVATING correlation survivors whose factor the user logged on at least one recent
     *  (`.last30`) day. Reuses `CorrelationEngine.scoredCandidates` — runs NO correlation stats of its own. */
    private fun activeAggravatingTriggers(
        snapshots: List<DaySnapshot>,
        today0: LocalDate,
        precomputed: List<CorrelationEngine.CorrelationFinding>?,
        suppression: Suppression?,
    ): Int {
        // Issue #29: the findings of the ONE correlation run when `InsightsEngine` supplies them.
        // Issue #26: "a factor you have logged recently" is about the same day, so only same-day findings
        // count here.
        val findings = (precomputed ?: CorrelationEngine.scoredCandidates(from = snapshots, asOf = today0, suppression = suppression))
            .filter { it.lagDays == 0 }
        if (findings.isEmpty()) return 0

        val recent30 = TrendsEngine.bucket(snapshots, window = TrendWindow.LAST30, endingAt = today0)
        // The set of factor keys the user logged as PRESENT on at least one recent day.
        val recentlyActiveFactorKeys = activeFactorKeys(recent30)

        var count = 0
        for (finding in findings) {
            if (finding.direction != CorrelationEngine.RecommendationDirection.AGGRAVATING) continue
            val factorKey = factorKey(finding.signalKey) ?: continue
            if (recentlyActiveFactorKeys.contains(factorKey)) count += 1
        }
        return count
    }

    /** The set of `Factor.key`s that are PRESENT on at least one day in `bucket` (the recently-active factors).
     *
     *  WR-02 — INTENTIONAL ASYMMETRY (do NOT "fix" by adding cyclePhase keys): this set DELIBERATELY omits the
     *  `cyclePhase.<phase>` factor family. Cycle-phase contribution is ALREADY the job of Signal C; emitting
     *  cyclePhase keys HERE too would let one cycle-phase signal raise confidence via BOTH Signal B and Signal
     *  C — double-counting the same evidence. Keep the omission. */
    private fun activeFactorKeys(bucket: List<DaySnapshot>): Set<String> {
        val keys = HashSet<String>()
        for (snap in bucket) {
            for (tag in snap.foodTags) keys.add(Factor.Food(tag).key)
            val type = snap.activityType
            if (type != null) {
                keys.add(Factor.ActivityPresent.key)
                keys.add(Factor.Activity(type).key)
            }
            if (snap.sleepQuality == SleepQuality.POOR) keys.add(Factor.SleepPoor.key)
            val stress = snap.stress
            if (stress != null && stress >= Factor.highStressThreshold) keys.add(Factor.StressHigh.key)
            val mood = snap.mood
            if (mood != null && mood <= Factor.lowMoodThreshold) keys.add(Factor.MoodLow.key)
            if (snap.medicationsTaken.isNotEmpty()) keys.add(Factor.MedicationTaken.key)
            if (snap.tookPRN) keys.add(Factor.PrnTaken.key)
        }
        return keys
    }

    /** The two-component `<family>.<value>` factor key from a `correlation.<factor.key>.<target…>` signalKey
     *  (`food.dairy`, `sleep.poor`, `cyclePhase.luteal`, …), or `null` if the shape is unexpected. */
    private fun factorKey(correlationSignalKey: String): String? {
        val parts = correlationSignalKey.split(".")
        if (parts.size < 3 || parts[0] != "correlation") return null
        return "${parts[1]}.${parts[2]}"
    }

    // MARK: - Signal C: cycle-phase proximity (reuse CyclePhaseMapper, never re-derive).

    /** `true` iff `today` falls in an estimated phase window AND that phase is the one with the MOST logged
     *  dominant-symptom days historically (a "historically higher-symptom phase"). Reuses
     *  `CyclePhaseMapper.phaseWindows` — inherits []-on-suppressed/irregular/<2-cycle (no windows → false). */
    private fun cyclePhaseProximity(
        rising: RisingSignal,
        snapshots: List<DaySnapshot>,
        today0: LocalDate,
        suppression: Suppression?,
    ): Boolean {
        val windows = estimatedPhaseWindows(snapshots, today0 = today0, suppression = suppression)
        if (windows.isEmpty()) return false

        // Which phase is today in? (null → not near any phase window.)
        val todayPhase = CyclePhaseMapper.phase(today0, windows) ?: return false

        // The historically-highest dominant-symptom phase: count logged dominant-symptom days per phase across
        // all history. today's phase must BE that phase to count as "near a higher-symptom phase".
        val perPhaseSymptomDays = HashMap<CyclePhase, Int>()
        for (snap in snapshots) {
            val phase = CyclePhaseMapper.phase(snap.day, windows) ?: continue
            // WR-03 — count a day toward "historically higher-symptom phase" only when the dominant symptom was
            // logged WITH A SEVERITY (`severity != null`), the SAME logged-severity basis the rising spine and
            // the 21-day evidence floor use. Counting bare presence here would make this corroborating signal
            // MORE permissive than the spine it strengthens — the opposite of the bias-to-withhold posture.
            if (snap.symptoms.any { it.type == rising.symptom && it.severity != null }) {
                perPhaseSymptomDays[phase] = (perPhaseSymptomDays[phase] ?: 0) + 1
            }
        }
        // Deterministic argmax: most days wins; tie → lowest rawValue.
        val highest = perPhaseSymptomDays.entries
            .sortedWith(compareByDescending<Map.Entry<CyclePhase, Int>> { it.value }.thenBy { it.key.raw })
            .firstOrNull()?.key
        if (highest == null || (perPhaseSymptomDays[highest] ?: 0) <= 0) return false
        return todayPhase == highest
    }

    /** Re-derive the current cycle's estimated phase windows the SAME way `CyclePhaseMapper.insights` does,
     *  reused verbatim (D-04/D-17). Suppressed/irregular/<2-cycle → `[]` (no proximity). */
    private fun estimatedPhaseWindows(
        snapshots: List<DaySnapshot>,
        today0: LocalDate,
        suppression: Suppression?,
    ): List<CyclePhaseMapper.PhaseWindow> {
        return CyclePhaseMapper.cycleModel(snapshots, suppression)?.windows ?: emptyList()
    }

    // MARK: - Bounded combine (D-03 — start LOW, +1 notch each, CAP MEDIUM, NEVER HIGH).

    /** Start at `LOW` (the rising spine exists); `+1 notch` if any aggravating trigger is currently active;
     *  `+1 notch` if today is near a historically higher-symptom phase; CAP at `MEDIUM`. NEVER `HIGH` — a
     *  flare warning is uncertainty-first even at its strongest. */
    private fun boundedConfidence(activeTriggerCount: Int, nearHigherPhase: Boolean): InsightConfidence {
        var notches = 1 // LOW — the rising spine is present.
        if (activeTriggerCount >= 1) notches += 1
        if (nearHigherPhase) notches += 1
        val capped = minOf(notches, InsightConfidence.MEDIUM.value) // cap at MEDIUM (value 2), never HIGH.
        return InsightConfidence.entries.firstOrNull { it.value == capped } ?: InsightConfidence.LOW
    }

    // MARK: - The "what's contributing" note (from the TYPED signals, NEVER parsed copy).

    /** The curated `FlareCopyText.contributing` line — appended ONLY when at least one secondary signal fired.
     *  Derived from the TYPED signals, never parsed from the audited copy. `null` when only the bare rising
     *  spine exists. */
    private fun contributingNote(activeTriggerCount: Int, nearHigherPhase: Boolean): String? =
        if (activeTriggerCount >= 1 || nearHigherPhase) FlareCopyText.contributing else null

    // MARK: - Insight construction (stable signalKey "flare.warning", window .allTime, words-only).

    /** The one bounded `.flare` warning. Stable window-independent signalKey "flare.warning" (D-07);
     *  `.allTime` window; words-only (`points: []`); `sampleSize == evidence`. */
    private fun makeFlareInsight(
        confidence: InsightConfidence,
        evidence: Int,
        contributing: String?,
        extra: List<String> = emptyList(),
    ): Insight {
        val detail = (listOf(FlareCopyText.detail) + listOfNotNull(contributing) + extra).joinToString(" ")
        return Insight.derived(
            kind = InsightKind.FLARE,
            window = TrendWindow.ALL_TIME,
            signalKey = "flare.warning",
            headline = FlareCopyText.headline,
            detail = detail,
            confidence = confidence,
            points = emptyList(),
            sampleSize = evidence,
        )
    }

    /** The single honest "not enough data yet" notice (A3 cusp: a real recent rise but sub-21 evidence). SHARES
     *  the SAME signalKey "flare.warning" (one flare signal); the typed `isInsufficiencyNotice` marker (NOT a
     *  signalKey suffix — WR-01) carries it past the gate's min-sample + confidence floor. */
    private fun insufficiencyNotice(evidence: Int): Insight =
        Insight.derived(
            kind = InsightKind.FLARE,
            window = TrendWindow.ALL_TIME,
            signalKey = "flare.warning",
            headline = FlareCopyText.insufficientTitle,
            detail = FlareCopyText.insufficientSubtitle,
            confidence = InsightConfidence.NONE,
            points = emptyList(),
            sampleSize = evidence,
            isInsufficiencyNotice = true,
        )
}

// MARK: - Package-internal curated copy mirror (BYTE-IDENTICAL to the app's audited FlareCopy).

/** PACKAGE-LOCAL MIRROR of the app's `FlareCopy`: the package CANNOT import the app target (SC1), so the SAME
 *  curated, calm, uncertainty-first, NON-alarmist strings are duplicated here as data and MUST stay
 *  byte-identical with the app surface.
 *
 *  SUBSTRING TRAP: every word is CURATED to avoid the forbidden substrings ENTIRELY. The two LOAD-BEARING
 *  traps Phase 12 dodges (verified BY HAND against alarmist ∪ causal ∪ imperative ∪ gendered ∪ numeric):
 *    • "more difficult days" — no "her" (avoids the "higher" gendered trap), no "predict", no alarmist word.
 *    • the detail deliberately OMITS "not a prediction" (that would trip "predict") — the not-medical-advice
 *      framing is carried by the pinned DisclaimerBanner + "discuss with your clinician".
 *    • "warning" appears ONLY in `sectionFlare` ("Flare early-warning", D-07) — the one sanctioned use. */
internal object FlareCopyText {

    /** The "Flare early-warning" section title (the ONLY sanctioned use of "warning", D-07). */
    val sectionFlare: String get() = loc("Flare early-warning", "Hinweis auf einen möglichen Schub")

    /** The calm, uncertainty-first headline ("more difficult days", NOT "higher-symptom days"). */
    val headline: String
        get() = loc(
            "Your recent pattern looks similar to times before more difficult days.",
            "Dein Muster der letzten Tage ähnelt Zeiten vor schwierigeren Tagen.",
        )

    /** The honest "your own data, keep an eye on it, discuss with your clinician" detail line. */
    val detail: String
        get() = loc(
            "This is a pattern in your own data — something to keep an eye on and discuss with your clinician.",
            "Das ist ein Muster in deinen eigenen Daten \u2013 etwas, das du im Blick behalten und mit deinem Behandlungsteam besprechen kannst.",
        )

    /** The optional "what's contributing" line, appended ONLY when a secondary signal fired (from the TYPED
     *  engine signals, never parsed copy). */
    val contributing: String
        get() = loc(
            "Based on a recent rising pattern and a factor you have logged recently.",
            "Grundlage: ein zuletzt ansteigendes Muster und ein Faktor, den du kürzlich eingetragen hast.",
        )

    /** What a harder stretch means for this user, in their own numbers. */
    fun definition(symptom: String, above: Int): String = loc(
        "$symptom: a harder stretch here means two or more days within a week above $above, a level you stayed " +
            "at or below on at least four of five logged days.",
        "$symptom: Eine schwierigere Phase bedeutet hier zwei oder mehr Tage innerhalb einer Woche über $above \u2013 ein Wert, den du an mindestens vier von fünf eingetragenen Tagen nicht überschritten hast.",
    )

    /** How often the same pattern was followed by a harder stretch in the user's own past year. */
    fun trackRecord(signals: Int, held: Int): String = when (signals) {
        0 -> loc(
            "This pattern has not shown in your earlier entries, so there is no record yet of how often a " +
                "harder stretch followed.",
            "In deinen früheren Einträgen war dieses Muster noch nicht zu sehen. Wie oft danach eine schwierigere Phase folgte, lässt sich deshalb noch nicht sagen.",
        )
        1 -> if (held == 1) {
            loc(
                "The one earlier time this pattern showed, a harder stretch followed within a week.",
                "Das eine Mal, als dieses Muster früher zu sehen war, folgte innerhalb einer Woche eine schwierigere Phase.",
            )
        } else {
            loc(
                "The one earlier time this pattern showed, no harder stretch followed within a week.",
                "Das eine Mal, als dieses Muster früher zu sehen war, folgte innerhalb einer Woche keine schwierigere Phase.",
            )
        }
        else -> loc(
            "Looking back over the past year, a harder stretch followed within a week on $held of the " +
                "$signals earlier occasions this pattern showed.",
            "Im Rückblick auf das letzte Jahr folgte in $held von $signals früheren Fällen, in denen dieses Muster zu sehen war, innerhalb einer Woche eine schwierigere Phase.",
        )
    }

    /** Added when the card is shown although the pattern mostly was not followed by a harder stretch. */
    val largerThanMisses: String
        get() = loc(
            "This time the rise is larger than on each of the earlier occasions that no harder stretch followed.",
            "Diesmal ist der Anstieg größer als in jedem der früheren Fälle, auf die keine schwierigere Phase folgte.",
        )

    /** The insufficiency-notice title (reuses the sparse-title wording for parity). */
    val insufficientTitle: String get() = loc("Not enough data yet.", "Noch nicht genug Daten.")

    /** The insufficiency-notice subtitle — the honest "keep logging" framing. */
    val insufficientSubtitle: String
        get() = loc("Keep logging and this fills in over time.", "Mit jedem weiteren Eintrag füllt sich das nach und nach.")
}

// MARK: - Cross-boundary drift-guard surface — the ONLY public window onto the copy mirror.

/** PUBLIC, TEST-SUPPORT-ONLY window onto the package-internal `FlareCopyText` mirror the APP duplicates and
 *  must keep in sync. The app test target sees ONLY the package's PUBLIC API, so the package-internal
 *  `FlareCopyText` strings are invisible to it. This shim forwards those mirrored strings — and NOTHING else —
 *  so an app-side test (`FlareCopyDriftTests`) can assert byte-identity and a future edit to ONE side without
 *  the other fails a test. The forwarded values are pure data with no behavior; exposing them does NOT widen
 *  the engine's API or the Foundation-only boundary.
 *
 *  The `ForbiddenTerms.alarmist` list forwarder (deferred from 17-07) now lands here too, since
 *  `ForbiddenTerms` exists in the package as of 17-08 — an app-side test can assert the app's alarmist list
 *  stays set-equal to the package's. */
object FlareDriftGuard {

    /** The package-internal `FlareCopyText.headline` mirror, for byte-identity comparison against the app's
     *  audited `FlareCopy.headline`. */
    val packageHeadline: String get() = FlareCopyText.headline

    /** The package-internal `FlareCopyText.detail` mirror. */
    val packageDetail: String get() = FlareCopyText.detail

    /** The package-internal `FlareCopyText.contributing` mirror. */
    val packageContributing: String get() = FlareCopyText.contributing

    /** The package-internal `FlareCopyText.sectionFlare` mirror. */
    val packageSectionFlare: String get() = FlareCopyText.sectionFlare

    /** The package-internal `FlareCopyText.insufficientTitle` mirror. */
    val packageInsufficientTitle: String get() = FlareCopyText.insufficientTitle

    /** The package-internal `FlareCopyText.insufficientSubtitle` mirror. */
    val packageInsufficientSubtitle: String get() = FlareCopyText.insufficientSubtitle

    /** The package-internal `ForbiddenTerms.alarmist` list, for the app-side set-equality drift assertion. */
    val packageForbiddenAlarmist: List<String> get() = ForbiddenTerms.alarmist
}
