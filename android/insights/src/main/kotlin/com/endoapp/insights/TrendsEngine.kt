// EndoInsights (:insights) — the pure, deterministic descriptive-trends engine.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/TrendsEngine.swift` (INST-01 / SC2). Pure-JVM
// (no android./androidx.; `java.time.LocalDate` only — the BoundaryLint is the proof). Swift's `enum`
// namespace becomes a Kotlin `object`; per Pattern 2 the injected `Calendar` is DROPPED and `today` is a
// `LocalDate`. Same inputs + same injected `today` → an equal `List<Insight>`.
//
// HONESTY (D-03/D-08/D-16, the endo pitfalls):
//   • absence ≠ 0 — a null reading is EXCLUDED from a mean's denominator, never summed as 0.
//   • no phantom cycle — the bleeding trend is GATED on `!suppressed && bleedingDayCount >= 1`
//     (mirrors `CycleMath.summarize`'s `if isSuppressed { return .suppressed }` short-circuit — SC3).
//   • no false precision — below the per-trend `minLoggedDays` threshold the engine NEVER emits a
//     misleading trend (D-08). For symptom FREQUENCY specifically it surfaces an explicit "not enough
//     data yet" Insight; every other sub-threshold path stays HONESTLY SILENT.
//   • descriptive, non-causal copy — no "trigger/causes/cause/will" (D-16).
package com.endoapp.insights

import java.time.LocalDate
import java.util.Locale

/** Pure descriptive-trends engine. No store, no UI, no I/O, no logging — value-in/value-out. */
object TrendsEngine {

    // MARK: - Tunable, unit-asserted constants (no buried magic numbers — D-08).

    /** Minimum logged days for a signal in a window before a confident trend is emitted. Below this the
     *  engine emits an explicit "not enough data" Insight (mirrors `CycleMath`'s "≥ 2 cycles" spirit). */
    const val minLoggedDays: Int = 3

    /** The half-band (in the signal's units) within which a recent-vs-prior delta reads as "steady",
     *  avoiding false precision on tiny movements. */
    const val directionBand: Double = 0.5

    /** The band as a share of the scale (GitHub issue #27): 5% of the range, so the 0…10 scales keep 0.5
     *  and the 1…5 mood scale gets 0.2. */
    const val directionBandShare: Double = 0.05

    /** The range of a symptom severity and of stress (0…10). */
    const val tenPointScaleRange: Double = 10.0

    /** The range of the mood scale (1…5). */
    const val moodScaleRange: Double = 4.0

    fun directionBand(forScaleRange: Double): Double = forScaleRange * directionBandShare

    // MARK: - The single public entry point (mirrors CycleMath.summarize).

    /** Descriptive trends over the 7/30/90-day + all-time windows anchored on absolute calendar dates
     *  ending at the injected `today` (NOT cycle phase). */
    fun trends(from: List<DaySnapshot>, asOf: LocalDate): List<Insight> = trends(from, asOf, null)

    internal fun trends(from: List<DaySnapshot>, asOf: LocalDate, explicit: Suppression?): List<Insight> {
        val today0 = asOf // LocalDate is already day-identity — startOfDay is a no-op.
        val suppression = Suppression.resolve(explicit, from)
        val out = mutableListOf<Insight>()

        for (window in TrendWindow.entries) {
            val recent = bucket(from, window = window, endingAt = today0)
            // The immediately-prior equal-length window (null for allTime → no direction).
            val prior = priorBucket(from, window = window, endingAt = today0)

            out += symptomTrends(recent = recent, prior = prior, window = window)
            out += factorTrends(recent = recent, prior = prior, window = window)
            // Issue #28: a window that touches a suppression period shows no bleeding trend; a window that
            // lies entirely outside every period does.
            val windowStart = windowLength(window)?.let { today0.minusDays((it - 1).toLong()) }
                ?: recent.minOfOrNull { it.day }
            val touchesSuppression = windowStart?.let { suppression.intersects(minOf(it, today0), today0) } ?: false
            out += bleedingTrend(recent = recent, window = window, touchesSuppression = touchesSuppression)
        }
        return out
    }

    // MARK: - Window bucketing (DST-safe day math — never epoch arithmetic).

    /** The snapshots whose `day` falls in `[end-(N-1) … end]` inclusive (allTime = everything). */
    fun bucket(snapshots: List<DaySnapshot>, window: TrendWindow, endingAt: LocalDate): List<DaySnapshot> {
        val n = windowLength(window) ?: return snapshots
        val start0 = endingAt.minusDays((n - 1).toLong())
        return snapshots.filter { snap ->
            val d = snap.day
            d >= start0 && d <= endingAt
        }
    }

    /** The immediately-prior equal-length window `[end-(2N-1) … end-N]`; null for allTime. */
    fun priorBucket(snapshots: List<DaySnapshot>, window: TrendWindow, endingAt: LocalDate): List<DaySnapshot>? {
        val n = windowLength(window) ?: return null
        val priorEnd = endingAt.minusDays(n.toLong())
        val priorStart = endingAt.minusDays((2 * n - 1).toLong())
        return snapshots.filter { snap ->
            val d = snap.day
            d >= priorStart && d <= priorEnd
        }
    }

    /** Day-length of a finite window; null for `allTime`. */
    fun windowLength(window: TrendWindow): Int? = when (window) {
        TrendWindow.LAST7 -> 7
        TrendWindow.LAST30 -> 30
        TrendWindow.LAST90 -> 90
        TrendWindow.ALL_TIME -> null
    }

    // MARK: - Per-symptom severity mean + frequency (D-05/D-07).

    fun symptomTrends(recent: List<DaySnapshot>, prior: List<DaySnapshot>?, window: TrendWindow): List<Insight> {
        val typesLogged = recent.flatMap { it.symptoms.map { s -> s.type } }.toSet()
        val out = mutableListOf<Insight>()
        val daysWithAnyLog = recent.size

        for (type in typesLogged.sortedBy { it.raw }) {
            val label = displayName(type)
            val daysPresent = recent.count { snap -> snap.symptoms.any { it.type == type } }

            // --- Frequency trend (days-present / days-with-any-log) ---
            if (daysWithAnyLog >= minLoggedDays) {
                out.add(
                    Insight.derived(
                        kind = InsightKind.TREND,
                        window = window,
                        signalKey = "symptom.${type.raw}.frequency",
                        headline = loc(
                            "$label logged on $daysPresent of $daysWithAnyLog days you tracked anything",
                            "$label: an $daysPresent von $daysWithAnyLog Tagen mit Einträgen eingetragen",
                        ),
                        detail = loc(
                            "You logged ${label.lowercase()} on $daysPresent of the $daysWithAnyLog days you tracked anything ${windowPhrase(window)}.",
                            "${windowLead(window)} hast du $label an $daysPresent von $daysWithAnyLog Tagen mit Einträgen eingetragen.",
                        ),
                        confidence = confidence(daysPresent),
                        points = frequencyPoints(recent) { snap -> snap.symptoms.any { it.type == type } },
                        sampleSize = daysWithAnyLog,
                    ),
                )
            } else {
                out.add(
                    notEnoughData(signal = "symptom.${type.raw}.frequency", label = label, window = window, loggedDays = daysWithAnyLog),
                )
            }

            // --- Severity-mean trend (null severities excluded from the denominator) ---
            val severities = recent.mapNotNull { snap ->
                snap.symptoms.firstOrNull { it.type == type }?.severity
            }.map { it.toDouble() }
            if (severities.size >= minLoggedDays) {
                val mean = average(severities)!!
                val dir = direction(
                    recentMean = mean,
                    priorMean = prior?.let { meanSeverity(it, type) },
                    window = window,
                )
                out.add(
                    Insight.derived(
                        kind = InsightKind.TREND,
                        window = window,
                        signalKey = "symptom.${type.raw}.severity",
                        headline = loc(
                            "$label severity averaged ${format(mean)} ${windowPhrase(window)}",
                            "$label: Stärke im Schnitt ${format(mean)} ${windowPhrase(window)}",
                        ),
                        detail = loc(
                            "Average logged ${label.lowercase()} severity was ${format(mean)}${directionPhrase(dir, window)}.",
                            "$label: Die eingetragene Stärke lag im Schnitt bei ${format(mean)}${directionPhrase(dir, window)}.",
                        ),
                        confidence = confidence(severities.size),
                        points = severityPoints(recent, type),
                        sampleSize = severities.size,
                    ),
                )
            }
        }
        return out
    }

    // MARK: - Per-factor frequency + stress/mood means (D-05/D-07).

    fun factorTrends(recent: List<DaySnapshot>, prior: List<DaySnapshot>?, window: TrendWindow): List<Insight> {
        val out = mutableListOf<Insight>()

        // Stress mean (null excluded).
        scaleMeanTrend(recent, prior, window, value = { it.stress?.toDouble() }, label = loc("stress", "Stress"), signal = "factor.stress.mean", scaleRange = tenPointScaleRange)
            ?.let { out.add(it) }
        // Mood mean (null excluded).
        scaleMeanTrend(recent, prior, window, value = { it.mood?.toDouble() }, label = loc("mood", "Stimmung"), signal = "factor.mood.mean", scaleRange = moodScaleRange)
            ?.let { out.add(it) }

        // Poor-sleep-day frequency (denominator = days sleep quality was logged).
        val sleepDays = recent.count { it.sleepQuality != null }
        val poorDays = recent.count { it.sleepQuality == SleepQuality.POOR }
        if (sleepDays >= minLoggedDays && poorDays >= 1) {
            out.add(
                Insight.derived(
                    kind = InsightKind.TREND,
                    window = window,
                    signalKey = "factor.sleep.poor.frequency",
                    headline = loc(
                        "Poor sleep on $poorDays of $sleepDays logged sleep days",
                        "Schlechter Schlaf an $poorDays von $sleepDays Tagen mit Schlaf-Eintrag",
                    ),
                    detail = loc(
                        "You rated sleep poor on $poorDays of the $sleepDays days you logged sleep ${windowPhrase(window)}.",
                        "${windowLead(window)} hast du deinen Schlaf an $poorDays von $sleepDays Tagen mit Schlaf-Eintrag als schlecht bewertet.",
                    ),
                    confidence = confidence(sleepDays),
                    points = frequencyPoints(recent.filter { it.sleepQuality != null }) { it.sleepQuality == SleepQuality.POOR },
                    sampleSize = sleepDays,
                ),
            )
        }
        return out
    }

    fun scaleMeanTrend(
        recent: List<DaySnapshot>,
        prior: List<DaySnapshot>?,
        window: TrendWindow,
        value: (DaySnapshot) -> Double?,
        label: String,
        signal: String,
        scaleRange: Double = tenPointScaleRange,
    ): Insight? {
        val readings = recent.mapNotNull(value)
        if (readings.size < minLoggedDays) return null
        val mean = average(readings)!!
        val priorMean = prior?.mapNotNull(value)?.let { if (it.isEmpty()) null else average(it) }
        val dir = direction(recentMean = mean, priorMean = priorMean, window = window, band = directionBand(scaleRange))
        return Insight.derived(
            kind = InsightKind.TREND,
            window = window,
            signalKey = signal,
            headline = loc(
                "${label.replaceFirstChar { it.uppercase() }} averaged ${format(mean)} ${windowPhrase(window)}",
                "$label im Schnitt ${format(mean)} ${windowPhrase(window)}",
            ),
            detail = loc(
                "Average logged $label was ${format(mean)}${directionPhrase(dir, window)}.",
                "$label: Der eingetragene Durchschnitt lag bei ${format(mean)}${directionPhrase(dir, window)}.",
            ),
            confidence = confidence(readings.size),
            points = listOf(InsightPoint(date = lastDay(recent), value = mean)),
            sampleSize = readings.size,
        )
    }

    // MARK: - Bleeding-day frequency, GATED on !suppressed && bleedingDayCount >= 1 (SC3).

    fun bleedingTrend(recent: List<DaySnapshot>, window: TrendWindow, touchesSuppression: Boolean? = null): List<Insight> {
        // The suppressed short-circuit, mirroring CycleMath's `if isSuppressed`. If the window touches a
        // suppression period, OR there is no bleeding logged, emit NO bleeding/cycle trend (the no-phantom
        // proof). Called without `touchesSuppression`, the per-day flags decide.
        val anySuppressed = touchesSuppression ?: recent.any { it.suppressed }
        val bleedingDayCount = recent.count { it.flow != null }
        if (!(!anySuppressed && bleedingDayCount >= 1)) return emptyList()

        val total = recent.size
        return listOf(
            Insight.derived(
                kind = InsightKind.TREND,
                window = window,
                signalKey = "bleeding.frequency",
                headline = loc(
                    "Bleeding logged on $bleedingDayCount of $total days",
                    "Blutung an $bleedingDayCount von $total Tagen eingetragen",
                ),
                detail = loc(
                    "You logged bleeding on $bleedingDayCount of the $total days you tracked ${windowPhrase(window)}.",
                    "${windowLead(window)} hast du an $bleedingDayCount von $total Tagen mit Einträgen eine Blutung eingetragen.",
                ),
                confidence = confidence(bleedingDayCount),
                points = frequencyPoints(recent) { it.flow != null },
                sampleSize = total,
            ),
        )
    }

    // MARK: - "Not enough data" honesty Insight (D-08).

    fun notEnoughData(signal: String, label: String, window: TrendWindow, loggedDays: Int = 0): Insight =
        Insight.derived(
            kind = InsightKind.TREND,
            window = window,
            signalKey = "$signal.insufficient",
            headline = loc(
                "$label: not enough data yet",
                "$label: noch nicht genug Daten",
            ),
            detail = loc(
                "Not enough data yet to describe ${label.lowercase()} ${windowPhrase(window)} — keep logging.",
                "Noch nicht genug Daten, um $label ${windowPhrase(window)} zu beschreiben. Mit jedem weiteren Eintrag füllt sich das nach und nach.",
            ),
            confidence = InsightConfidence.NONE,
            points = emptyList(),
            sampleSize = loggedDays,
            isInsufficiencyNotice = true,
        )

    // MARK: - Pure helpers (each independently testable).

    /** Mean of a non-empty set of values; null for an empty set (null is NEVER coerced to 0). */
    fun average(values: List<Double>): Double? {
        if (values.isEmpty()) return null
        return values.sum() / values.size.toDouble()
    }

    fun meanSeverity(snapshots: List<DaySnapshot>, type: SymptomType): Double? =
        average(
            snapshots.mapNotNull { snap -> snap.symptoms.firstOrNull { it.type == type }?.severity }.map { it.toDouble() },
        )

    /** A coarse, non-causal direction: `up`/`down`/`steady` with a band to avoid false precision.
     *  `null` prior (allTime) → `NONE`. */
    enum class Direction { UP, DOWN, STEADY, NONE }

    fun direction(recentMean: Double, priorMean: Double?, window: TrendWindow, band: Double = directionBand): Direction {
        if (windowLength(window) == null || priorMean == null) return Direction.NONE
        val delta = recentMean - priorMean
        if (delta > band) return Direction.UP
        if (delta < -band) return Direction.DOWN
        return Direction.STEADY
    }

    /** Descriptive, NON-CAUSAL, present/past-tense phrasing of a direction (no "trigger/cause/will"). */
    fun directionPhrase(dir: Direction, window: TrendWindow): String = when (dir) {
        Direction.UP -> loc(", higher than the prior period", ", höher als im Zeitraum davor")
        Direction.DOWN -> loc(", lower than the prior period", ", niedriger als im Zeitraum davor")
        Direction.STEADY -> loc(", about the same as the prior period", ", etwa so wie im Zeitraum davor")
        Direction.NONE -> "" // allTime / no prior window → omit direction entirely
    }

    fun confidence(forLoggedDays: Int): InsightConfidence = when {
        forLoggedDays < minLoggedDays -> InsightConfidence.NONE
        forLoggedDays < 7 -> InsightConfidence.LOW
        forLoggedDays < 14 -> InsightConfidence.MEDIUM
        else -> InsightConfidence.HIGH
    }

    /**
     * One decimal, written the way the Swift engine writes it (`String(format: "%.1f")`): the EXACT
     * binary value, rounded half-to-even. `String.format` on the JVM rounds half-up, so a mean of exactly
     * 5.25 read "5.3" here and "5.2" on iOS (found by the shared golden vectors, issue #54). German
     * writes a decimal comma ([locDecimal]).
     */
    fun format(v: Double): String = locDecimal(v)

    fun windowPhrase(window: TrendWindow): String = when (window) {
        TrendWindow.LAST7 -> loc("in the last 7 days", "in den letzten 7 Tagen")
        TrendWindow.LAST30 -> loc("in the last 30 days", "in den letzten 30 Tagen")
        TrendWindow.LAST90 -> loc("in the last 90 days", "in den letzten 90 Tagen")
        TrendWindow.ALL_TIME -> loc("across all your logs", "über alle deine Einträge hinweg")
    }

    /** The same window as the opening of a German sentence ("In den letzten 7 Tagen hast du …"). German
     *  puts the time first so the verb can follow it; English keeps [windowPhrase] at the end. */
    fun windowLead(window: TrendWindow): String = when (window) {
        TrendWindow.LAST7 -> "In den letzten 7 Tagen"
        TrendWindow.LAST30 -> "In den letzten 30 Tagen"
        TrendWindow.LAST90 -> "In den letzten 90 Tagen"
        TrendWindow.ALL_TIME -> "Über alle deine Einträge hinweg"
    }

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

    fun lastDay(snapshots: List<DaySnapshot>): LocalDate =
        snapshots.map { it.day }.maxOrNull() ?: LocalDate.ofEpochDay(0)

    fun severityPoints(snapshots: List<DaySnapshot>, type: SymptomType): List<InsightPoint> =
        snapshots
            .mapNotNull { snap ->
                val sev = snap.symptoms.firstOrNull { it.type == type }?.severity ?: return@mapNotNull null
                InsightPoint(date = snap.day, value = sev.toDouble())
            }
            .sortedBy { it.date }

    fun frequencyPoints(snapshots: List<DaySnapshot>, predicate: (DaySnapshot) -> Boolean): List<InsightPoint> =
        snapshots
            .map { InsightPoint(date = it.day, value = if (predicate(it)) 1.0 else 0.0) }
            .sortedBy { it.date }
}
