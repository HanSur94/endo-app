// :insights — descriptive cards for the first weeks (GitHub issue #25). Mirror of the Swift
// `EarlyPatternsEngine`.
//
// Pure JVM. Value in, value out, `asOf` injected.
//
// The tested findings (cycle phase, possible associations) need weeks of data. These three cards need no
// test, because they only describe what was logged:
//   • the personal baseline of a symptom ("your usual severity is around 4"),
//   • the weekday with the highest and the lowest average so far,
//   • what changed against the period before, in one card.
// Each says how many days it rests on.
package com.endoapp.insights

import java.time.LocalDate
import kotlin.math.abs

/** Signal keys of the overview cards, so a host can place them first without repeating the strings. */
object InsightSignal {
    const val changes: String = "summary.changes"
    internal const val baselineSuffix: String = ".baseline"
    internal const val weekdaySuffix: String = ".weekday"

    /** `true` for the cards that sum up a symptom or a period (baseline, weekday, what changed). */
    fun isOverview(signalKey: String): Boolean =
        signalKey == changes || signalKey.endsWith(baselineSuffix) || signalKey.endsWith(weekdaySuffix)
}

internal object EarlyPatternsEngine {

    /** Severity readings a symptom needs before its usual level is described. */
    const val baselineMinReadings: Int = 7
    /** The baseline is described for the symptoms logged most, not for every one. */
    const val baselineSymptomLimit: Int = 2
    /** Severity readings needed before weekdays are compared (two full weeks). */
    const val weekdayMinReadings: Int = 14
    /** Readings a weekday needs to take part in the comparison. */
    const val weekdayMinPerDay: Int = 2
    /** Weekdays that must take part, so "highest" and "lowest" are picked from more than a pair. */
    const val weekdayMinDays: Int = 3
    /** The highest and lowest weekday must differ by at least this many points, or nothing is said. */
    const val weekdayMinSpread: Double = 1.0
    /** From this many readings on both named weekdays the card is no longer "low". */
    const val weekdayMediumReadings: Int = 8
    /** Readings a symptom needs in BOTH periods to be compared. */
    const val changeMinReadings: Int = 3
    /** The biggest changes are named; the rest is summed up. */
    const val changeLimit: Int = 3

    private data class Reading(val day: LocalDate, val value: Int)

    fun insights(from: List<DaySnapshot>, asOf: LocalDate): List<Insight> {
        // One snapshot per day, in day order (the same defence as CorrelationEngine).
        val snapshots = from.associateBy { it.day }.values.sortedBy { it.day }

        val out = mutableListOf<Insight>()
        changesCard(snapshots, asOf)?.let { out.add(it) }

        // Symptoms by number of severity readings, most first.
        val ranked = SymptomType.entries
            .map { it to readings(snapshots, it) }
            .filter { it.second.isNotEmpty() }
            .sortedWith(compareByDescending<Pair<SymptomType, List<Reading>>> { it.second.size }.thenBy { it.first.raw })

        for ((type, values) in ranked.take(baselineSymptomLimit)) {
            if (values.size >= baselineMinReadings) out.add(baselineCard(type, values))
        }
        ranked.firstOrNull()?.let { (type, values) -> weekdayCard(type, values)?.let { out.add(it) } }
        return out
    }

    /** The day's severity for one symptom, as `TrendsEngine` reads it (a symptom without severity is skipped). */
    private fun readings(snapshots: List<DaySnapshot>, type: SymptomType): List<Reading> =
        snapshots.mapNotNull { snap ->
            val severity = snap.symptoms.firstOrNull { it.type == type }?.severity ?: return@mapNotNull null
            Reading(snap.day, severity)
        }

    // MARK: - Personal baseline

    private fun baselineCard(type: SymptomType, readings: List<Reading>): Insight {
        val label = TrendsEngine.displayName(type)
        val sorted = readings.map { it.value }.sorted()
        val n = sorted.size
        // Lower median and nearest-rank quartiles: whole numbers that were actually logged.
        val median = sorted[(n - 1) / 2]
        val lowerQuartile = sorted[(n - 1) / 4]
        val upperQuartile = sorted[(3 * (n - 1)) / 4]
        return Insight.derived(
            kind = InsightKind.TREND, window = TrendWindow.ALL_TIME,
            signalKey = "symptom.${type.raw}${InsightSignal.baselineSuffix}",
            headline = loc(
                "$label: your usual severity is around $median",
                "$label: deine übliche Stärke liegt bei etwa $median",
            ),
            detail = loc(
                "Across $n logged days, half of your readings were between $lowerQuartile and $upperQuartile; " +
                    "the lowest was ${sorted.first()} and the highest ${sorted.last()}.",
                "Über $n eingetragene Tage lag die Hälfte deiner Werte zwischen $lowerQuartile und $upperQuartile; " +
                    "der niedrigste war ${sorted.first()}, der höchste ${sorted.last()}.",
            ),
            confidence = TrendsEngine.confidence(forLoggedDays = n),
            points = readings.map { InsightPoint(date = it.day, value = it.value.toDouble()) },
            sampleSize = n,
        )
    }

    // MARK: - Highest and lowest weekday

    private data class WeekdayMean(val index: Int, val mean: Double, val count: Int)

    private fun weekdayCard(type: SymptomType, readings: List<Reading>): Insight? {
        if (readings.size < weekdayMinReadings) return null
        // Monday = 0 … Sunday = 6.
        val byWeekday = readings.groupBy({ it.day.dayOfWeek.value - 1 }, { it.value.toDouble() })
        val means = (0..6).mapNotNull { index ->
            val values = byWeekday[index] ?: return@mapNotNull null
            if (values.size < weekdayMinPerDay) return@mapNotNull null
            WeekdayMean(index, TrendsEngine.average(values) ?: return@mapNotNull null, values.size)
        }
        if (means.size < weekdayMinDays) return null
        // Ties go to the earlier weekday, so the card does not flip between recomputes.
        var highest = means[0]
        var lowest = means[0]
        for (entry in means.drop(1)) {
            if (entry.mean > highest.mean) highest = entry
            if (entry.mean < lowest.mean) lowest = entry
        }
        if (highest.mean - lowest.mean < weekdayMinSpread) return null

        val label = TrendsEngine.displayName(type)
        val high = TrendsEngine.format(highest.mean)
        val low = TrendsEngine.format(lowest.mean)
        return Insight.derived(
            kind = InsightKind.TREND, window = TrendWindow.ALL_TIME,
            signalKey = "symptom.${type.raw}${InsightSignal.weekdaySuffix}",
            headline = loc(
                "$label: highest on ${weekdaysEN[highest.index]}, lowest on ${weekdaysEN[lowest.index]} so far",
                "$label: bisher ${weekdayAdverbsDE[highest.index]} am stärksten, ${weekdayAdverbsDE[lowest.index]} am schwächsten",
            ),
            detail = loc(
                "Average severity was $high across ${highest.count} ${weekdaysEN[highest.index]} and " +
                    "$low across ${lowest.count} ${weekdaysEN[lowest.index]}. " +
                    "With this few days per weekday, the order can change as you log more.",
                "Die Stärke lag im Schnitt bei $high an ${highest.count} ${weekdaysDativeDE[highest.index]} und bei $low an " +
                    "${lowest.count} ${weekdaysDativeDE[lowest.index]}. Bei so wenigen Tagen je Wochentag kann sich die Reihenfolge noch ändern.",
            ),
            confidence = if (minOf(highest.count, lowest.count) >= weekdayMediumReadings) InsightConfidence.MEDIUM else InsightConfidence.LOW,
            points = emptyList(),
            sampleSize = readings.size,
        )
    }

    private val weekdaysEN = listOf("Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays")
    private val weekdayAdverbsDE = listOf("montags", "dienstags", "mittwochs", "donnerstags", "freitags", "samstags", "sonntags")
    private val weekdaysDativeDE = listOf("Montagen", "Dienstagen", "Mittwochen", "Donnerstagen", "Freitagen", "Samstagen", "Sonntagen")

    // MARK: - What changed against the period before

    private data class Compared(val type: SymptomType, val recent: Double, val prior: Double, val readings: Int)

    /** One card for the last 30 days against the 30 before; with too little history for that, the last 7
     *  against the 7 before. `null` when no symptom has enough readings in both periods. */
    private fun changesCard(snapshots: List<DaySnapshot>, asOf: LocalDate): Insight? {
        for (window in listOf(TrendWindow.LAST30, TrendWindow.LAST7)) {
            val recent = TrendsEngine.bucket(snapshots, window, endingAt = asOf)
            val prior = TrendsEngine.priorBucket(snapshots, window, endingAt = asOf) ?: continue
            val length = TrendsEngine.windowLength(window) ?: continue

            val compared = SymptomType.entries.mapNotNull { type ->
                val now = readings(recent, type)
                val before = readings(prior, type)
                if (now.size < changeMinReadings || before.size < changeMinReadings) return@mapNotNull null
                val nowMean = TrendsEngine.average(now.map { it.value.toDouble() }) ?: return@mapNotNull null
                val beforeMean = TrendsEngine.average(before.map { it.value.toDouble() }) ?: return@mapNotNull null
                Compared(type, nowMean, beforeMean, minOf(now.size, before.size))
            }
            if (compared.isEmpty()) continue

            val changed = compared
                .filter { abs(it.recent - it.prior) > TrendsEngine.directionBand }
                .sortedWith(compareByDescending<Compared> { abs(it.recent - it.prior) }.thenBy { it.type.raw })
                .take(changeLimit)

            val headline: String
            var detail: String
            if (changed.isEmpty()) {
                headline = loc(
                    "The last $length days looked much like the $length days before",
                    "Die letzten $length Tage waren ähnlich wie die $length Tage davor",
                )
                detail = if (compared.size == 1) {
                    loc(
                        "Average severity for the one symptom you logged in both periods stayed within half a point.",
                        "Bei dem einen Symptom, das du in beiden Zeiträumen eingetragen hast, blieb die Stärke im Schnitt innerhalb eines halben Punkts.",
                    )
                } else {
                    loc(
                        "Average severity for the ${compared.size} symptoms you logged in both periods stayed within half a point.",
                        "Bei den ${compared.size} Symptomen, die du in beiden Zeiträumen eingetragen hast, blieb die Stärke im Schnitt innerhalb eines halben Punkts.",
                    )
                }
            } else {
                headline = loc(
                    "What changed ${TrendsEngine.windowPhrase(window)}",
                    "Was sich ${TrendsEngine.windowPhrase(window)} verändert hat",
                )
                detail = changed.joinToString(" ") { entry ->
                    val label = TrendsEngine.displayName(entry.type)
                    val now = TrendsEngine.format(entry.recent)
                    val before = TrendsEngine.format(entry.prior)
                    if (entry.recent > entry.prior) {
                        loc("$label severity averaged $now, up from $before.", "$label: Stärke im Schnitt $now, vorher $before.")
                    } else {
                        loc("$label severity averaged $now, down from $before.", "$label: Stärke im Schnitt $now, vorher $before.")
                    }
                }
                if (compared.size > changed.size) {
                    detail += loc(
                        " The other severities you logged in both periods stayed about the same.",
                        " Die übrigen Stärken, die du in beiden Zeiträumen eingetragen hast, blieben etwa gleich.",
                    )
                }
            }
            return Insight.derived(
                kind = InsightKind.TREND, window = window, signalKey = InsightSignal.changes,
                headline = headline, detail = detail,
                confidence = TrendsEngine.confidence(forLoggedDays = compared.minOf { it.readings }),
                points = emptyList(),
                sampleSize = recent.size,
            )
        }
        return null
    }
}
