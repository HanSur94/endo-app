// EndoInsights (:insights) — suppression as periods of time, and the optional run context (GitHub issue #28).
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/Suppression.swift`. Pure-JVM (`java.time.LocalDate`
// and `java.util.UUID` only).
//
// BEFORE: the app stamped its CURRENT "no natural cycle" setting onto every historical day, and the engines
// read it as one global switch: recommendations and the flare card vanished entirely, while correlations
// still tested the bleeding target.
//
// NOW: suppression is a list of periods. ONE rule, the same in every engine:
//   A suppressed day carries no cycle or bleeding information. Its bleeding is not a period day, it lies in
//   no estimated phase window, it is left out of the bleeding target, and a trend window that touches a
//   suppression period shows no bleeding-frequency trend. Days outside every period keep the full cycle
//   analysis. Nothing else is gated: symptom trends, lifestyle associations, recommendations and the flare
//   card stay.
//
// TWO WAYS IN, both supported:
//   • `InsightsContext.suppression` — explicit periods (the source of truth when given).
//   • each `DaySnapshot.suppressed` flag — the old path. Neighbouring flagged snapshots form a period; a
//     flagged LAST snapshot means the period is still going on.
package com.endoapp.insights

import java.time.LocalDate
import java.util.UUID

/** One stretch of time in which the user had no natural cycle. [start] and [end] are both INCLUSIVE;
 *  `end == null` means "still going on". */
data class SuppressionPeriod(val start: LocalDate, val end: LocalDate? = null) {
    companion object {
        /** Build the periods from a history of mode changes (the day a state began, and whether it is
         *  "suppressed"). Order does not matter. The day a suppressed state begins is the first suppressed
         *  day; the day a later non-suppressed state begins is the first natural day again. Two changes on
         *  the same day: the later one in the list wins. */
        fun periods(changes: List<Pair<LocalDate, Boolean>>): List<SuppressionPeriod> {
            val stateByDay = HashMap<LocalDate, Boolean>()
            for ((day, suppressed) in changes) stateByDay[day] = suppressed
            val out = mutableListOf<SuppressionPeriod>()
            var openStart: LocalDate? = null
            for (day in stateByDay.keys.sorted()) {
                val suppressed = stateByDay[day] ?: false
                val start = openStart
                if (suppressed) {
                    if (start == null) openStart = day
                } else if (start != null) {
                    val last = day.minusDays(1)
                    if (last >= start) out.add(SuppressionPeriod(start = start, end = last))
                    openStart = null
                }
            }
            openStart?.let { out.add(SuppressionPeriod(start = it, end = null)) }
            return out
        }
    }
}

/** Optional extra inputs for one engine run. Every field has a default. */
data class InsightsContext(
    /** `null` (default): suppression is read from each snapshot's own `suppressed` flag. Non-null: these
     *  periods are the source of truth and the per-day flags are ignored; an empty list means "never
     *  suppressed". */
    val suppression: List<SuppressionPeriod>? = null,
    /** Display names of the saved medications by id, for the per-medication cards. An id without a name is
     *  shown as "Medication 1", "Medication 2", … The name is put into the finished card AFTER the claims
     *  scan and is never analysed. */
    val medicationNames: Map<UUID, String> = emptyMap(),
)

/** The normalised form every engine reads: merged day ranges, ascending. */
internal class Suppression private constructor(val ranges: List<Range>) {

    /** `upper == null` = still going on. */
    data class Range(val lower: LocalDate, val upper: LocalDate?)

    val isEmpty: Boolean get() = ranges.isEmpty()

    /** Is this calendar day inside a period? */
    fun contains(day: LocalDate): Boolean =
        ranges.any { it.lower <= day && (it.upper == null || day <= it.upper) }

    /** Does any period share at least one day with `lower ... upper` (both inclusive)? */
    fun intersects(from: LocalDate, through: LocalDate): Boolean =
        ranges.any { it.lower <= through && (it.upper == null || from <= it.upper) }

    /** Is any day on or after `day` inside a period? */
    fun anyOnOrAfter(day: LocalDate): Boolean =
        ranges.any { it.upper == null || day <= it.upper }

    companion object {
        val none = Suppression(emptyList())

        /** From explicit periods. A period whose end lies before its start is dropped; overlapping and
         *  touching periods are merged. */
        fun of(periods: List<SuppressionPeriod>): Suppression {
            val raw = periods
                .filter { it.end == null || it.end >= it.start }
                .map { Range(it.start, it.end) }
                .sortedBy { it.lower }
            val merged = mutableListOf<Range>()
            for (range in raw) {
                val last = merged.lastOrNull()
                if (last == null) {
                    merged.add(range)
                    continue
                }
                val lastUpper = last.upper ?: continue // still going on: it swallows everything later
                if (range.lower <= lastUpper.plusDays(1)) {
                    val upper = range.upper?.let { maxOf(it, lastUpper) }
                    merged[merged.size - 1] = Range(last.lower, upper)
                } else {
                    merged.add(range)
                }
            }
            return Suppression(merged)
        }

        /** From the per-day flags (the old path): neighbouring flagged snapshots form one period — the
         *  unlogged days between them belong to it — and a flagged LAST snapshot leaves it open. */
        fun ofFlags(snapshots: List<DaySnapshot>): Suppression {
            val byDay = HashMap<LocalDate, Boolean>()
            for (snap in snapshots) byDay[snap.day] = snap.suppressed
            val ranges = mutableListOf<Range>()
            var runStart: LocalDate? = null
            var runLast: LocalDate? = null
            for (day in byDay.keys.sorted()) {
                if (byDay[day] == true) {
                    if (runStart == null) runStart = day
                    runLast = day
                } else {
                    val start = runStart
                    val last = runLast
                    if (start != null && last != null) {
                        ranges.add(Range(start, last))
                        runStart = null
                        runLast = null
                    }
                }
            }
            runStart?.let { ranges.add(Range(it, null)) }
            return Suppression(ranges)
        }

        /** The suppression a run uses: the explicit periods when given, else the per-day flags. */
        fun resolve(explicit: Suppression?, snapshots: List<DaySnapshot>): Suppression =
            explicit ?: ofFlags(snapshots)
    }
}
