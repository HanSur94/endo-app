// EndoInsights (:insights) — cards for logged data that reached no insight before (GitHub issue #30).
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/LoggedDataEngine.swift`. Pure-JVM.
//
// Medications used to collapse into one yes/no flag, pain regions were unused, and sleep hours and
// activity minutes were reduced to a threshold. This engine adds five DESCRIPTIVE cards. None of them is a
// test and none of them makes a claim about what a medication, sleep or activity does:
//   • per medication: the severity of the most-logged symptom in the 30 days before and the 30 days from
//     the first day the medication was logged. Two averages and their day counts, plus the sentence that
//     many things change over time. No word about the medication's effect.
//   • per pain region: "logged on x of the last 30 days", with the 30 days before for comparison.
//   • sleep hours / activity minutes: the average severity of the most-logged symptom in three bands.
//     Shown only when the bands differ by at least a point, with the note that the order can change.
//   • clots: "logged on x of the last N bleeding days", with the N bleeding days before for comparison.
//     Only days with logged bleeding count, and only those after the last suppression period (the rule of
//     `Suppression.kt`). Without a clots entry there is no card: a missing entry is not "no clots".
// All five are `TREND` insights, so the app renders them without a new kind.
//
// NAMES GO IN AFTER THE GATE. A medication name is the user's own text: it is never analysed and never
// passes the claims scan. A body-region name is a fixed label of the body map, but "Shoulder" contains
// "should", which the scan forbids in engine sentences. Both cards are therefore built with a placeholder,
// and [resolveNames] puts the names in AFTER the gate. The sentences around them are scanned.
//
// English and German ([InsightLanguage]), like the rest of the engine. Every sentence is built in this file.
package com.endoapp.insights

import java.time.LocalDate
import java.util.UUID

internal object LoggedDataEngine {

    // MARK: - Tunable, unit-asserted constants (the same values as the Swift engine).

    /** Days compared on each side of a medication's first logged day, and the length of the region window. */
    const val windowDays: Int = 30

    /** Severity readings needed on EACH side of the first logged day. */
    const val medicationMinReadings: Int = 5

    /** At most this many medication cards (the most recently first-logged ones). */
    const val medicationLimit: Int = 3

    /** A region needs at least this many marked days in the window. */
    const val regionMinDays: Int = 3

    /** At most this many region cards. */
    const val regionLimit: Int = 3

    /** A band needs at least this many days with a severity. */
    const val bandMinDays: Int = 5

    /** At least this many bands have to qualify. */
    const val bandMinCount: Int = 2

    /** The highest and the lowest band mean have to differ by at least this many severity points. */
    const val bandMinSpread: Double = 1.0

    /** With at least this many days in every shown band the card is `MEDIUM`, else `LOW`. */
    const val bandMediumDays: Int = 8

    /** The clots card looks at this many of the most recent bleeding days (about two periods) … */
    const val clotBleedingDays: Int = 10

    /** … and needs at least this many (about one period). */
    const val clotMinBleedingDays: Int = 5

    /** Sleep-hour bands: under 6, 6 to 8 (both included), over 8. */
    const val sleepLowerHours: Double = 6.0
    const val sleepUpperHours: Double = 8.0

    /** Activity-minute bands: under 30, 30 to 60 (both included), over 60. */
    const val activityLowerMinutes: Double = 30.0
    const val activityUpperMinutes: Double = 60.0

    /** The longest name that is put into a card. */
    const val maxNameLength: Int = 40

    // MARK: - Entry point.

    fun insights(from: List<DaySnapshot>, asOf: LocalDate, explicit: Suppression? = null): List<Insight> {
        // One snapshot per day (last wins), ascending — the same defence as the other engines.
        val snapshots = from.associateBy { it.day }.values.sortedBy { it.day }
        val suppression = Suppression.resolve(explicit, snapshots)
        return medicationCards(snapshots, asOf) + regionCards(snapshots, asOf) + bandCards(snapshots) +
            clotCards(snapshots, asOf, suppression)
    }

    // MARK: - Placeholders.

    /** Private-use characters that frame a placeholder. */
    const val placeholderOpen: Char = '\uE000'
    const val placeholderClose: Char = '\uE001'
    private const val regionToken = "region"

    /** The placeholder of a medication name: `<ordinal>|<uuid>`. */
    fun placeholder(ordinal: Int, id: UUID): String =
        "$placeholderOpen$ordinal|${id.toString().lowercase()}$placeholderClose"

    /** The placeholder of a body-region name: `region|<position in the entry list>`. Not the raw value:
     *  "shoulder" would trip the scan just the same. */
    fun placeholder(region: BodyRegion): String = "$placeholderOpen$regionToken|${region.ordinal}$placeholderClose"

    /** Replace every placeholder in the finished cards. A medication: the user's own name for it when
     *  [names] has one, else "Medication 1", "Medication 2", … (the order the medications were first logged
     *  in). A body region: its label. Runs AFTER the claims scan, on purpose (see the file header). */
    fun resolveNames(insights: List<Insight>, names: Map<UUID, String>): List<Insight> = insights.map { insight ->
        if (!insight.headline.contains(placeholderOpen) && !insight.detail.contains(placeholderOpen)) insight
        else insight.copy(headline = resolve(insight.headline, names), detail = resolve(insight.detail, names))
    }

    private fun resolve(text: String, names: Map<UUID, String>): String {
        val out = StringBuilder()
        var token: StringBuilder? = null
        for (character in text) {
            val current = token
            if (character == placeholderOpen) {
                token = StringBuilder()
            } else if (character == placeholderClose && current != null) {
                out.append(displayName(current.toString(), names))
                token = null
            } else if (current != null) {
                current.append(character)
            } else {
                out.append(character)
            }
        }
        return out.toString()
    }

    private fun displayName(token: String, names: Map<UUID, String>): String {
        val parts = token.split("|", limit = 2)
        if (parts.size == 2 && parts[0] == regionToken) {
            val index = parts[1].toIntOrNull() ?: return ""
            return BodyRegion.entries.getOrNull(index)?.displayName ?: ""
        }
        val ordinal = parts.firstOrNull()?.toIntOrNull() ?: 1
        if (parts.size == 2) {
            val id = runCatching { UUID.fromString(parts[1]) }.getOrNull()
            val raw = id?.let { names[it] }
            if (raw != null) {
                // One line, no control characters, bounded length.
                val cleaned = raw.filter { !it.isISOControl() && it != '\u2028' && it != '\u2029' }.trim(' ', '\t', '\u00A0')
                if (cleaned.isNotEmpty()) {
                    // Whole code points, so a cut never splits a surrogate pair.
                    val points = cleaned.codePoints().limit(maxNameLength.toLong()).toArray()
                    val bounded = String(points, 0, points.size)
                    return loc(bounded, quoted(bounded))
                }
            }
        }
        return loc("Medication $ordinal", "Medikament $ordinal")
    }

    // MARK: - Medication: before and after the first logged day.

    /** The severity of `type` on a day (the max when it is logged more than once), or `null`. */
    private fun severity(snap: DaySnapshot, type: SymptomType): Int? =
        snap.symptoms.filter { it.type == type }.mapNotNull { it.severity }.maxOrNull()

    private class Side(val type: SymptomType, val before: List<Double>, val after: List<Double>)

    fun medicationCards(snapshots: List<DaySnapshot>, today0: LocalDate): List<Insight> {
        // The first day each medication was logged, in order of that day (ties: by id).
        val firstDay = LinkedHashMap<UUID, LocalDate>()
        for (snap in snapshots) for (id in snap.medicationsTaken) if (id !in firstDay) firstDay[id] = snap.day
        val ordered = firstDay.entries.sortedWith(compareBy({ it.value }, { it.key.toString().uppercase() }))

        val cards = mutableListOf<Insight>()
        // Newest first-logged day first, so the cap keeps the most recent medications.
        for (index in ordered.indices.reversed()) {
            if (cards.size >= medicationLimit) break
            val id = ordered[index].key
            val first = ordered[index].value
            val beforeStart = first.minusDays(windowDays.toLong())
            val afterEnd = first.plusDays((windowDays - 1).toLong())
            if (afterEnd > today0) continue // the 30 days after are not over yet
            val before = snapshots.filter { it.day >= beforeStart && it.day < first }
            val after = snapshots.filter { it.day >= first && it.day <= afterEnd }

            // The symptom with the most severity readings that has enough of them on BOTH sides.
            val chosen = SymptomType.entries.mapNotNull { type ->
                val b = before.mapNotNull { severity(it, type) }.map { it.toDouble() }
                val a = after.mapNotNull { severity(it, type) }.map { it.toDouble() }
                if (b.size >= medicationMinReadings && a.size >= medicationMinReadings) Side(type, b, a) else null
            }.sortedWith(compareByDescending<Side> { it.before.size + it.after.size }.thenBy { it.type.raw })
                .firstOrNull() ?: continue
            val beforeMean = TrendsEngine.average(chosen.before) ?: continue
            val afterMean = TrendsEngine.average(chosen.after) ?: continue

            val label = TrendsEngine.displayName(chosen.type)
            val name = placeholder(ordinal = index + 1, id = id)
            cards.add(
                Insight.derived(
                    kind = InsightKind.TREND,
                    window = TrendWindow.ALL_TIME,
                    signalKey = "medication.${id.toString().lowercase()}.beforeAfter",
                    headline = loc(
                        "$label severity before and after you first logged $name",
                        "$label: Stärke vor und nach dem ersten Eintrag von $name",
                    ),
                    detail = loc(
                        "$label severity averaged ${TrendsEngine.format(beforeMean)} across ${chosen.before.size} logged days in the " +
                            "$windowDays days before you first logged $name, and ${TrendsEngine.format(afterMean)} across " +
                            "${chosen.after.size} logged days in the $windowDays days from that day on. Many things change over time, " +
                            "so this describes your log and says nothing about the medication itself.",
                        "$label: Die Stärke lag in den $windowDays Tagen vor dem ersten Eintrag von $name im Schnitt bei " +
                            "${TrendsEngine.format(beforeMean)} (${chosen.before.size} eingetragene Tage) und in den $windowDays Tagen ab " +
                            "diesem Tag bei ${TrendsEngine.format(afterMean)} (${chosen.after.size} eingetragene Tage). Im Lauf der Zeit " +
                            "ändert sich vieles; das beschreibt deine Einträge und sagt nichts über das Medikament selbst aus.",
                    ),
                    confidence = TrendsEngine.confidence(minOf(chosen.before.size, chosen.after.size)),
                    points = emptyList(),
                    sampleSize = chosen.before.size + chosen.after.size,
                ),
            )
        }
        return cards
    }

    // MARK: - Pain regions: logged on x of the last 30 days.

    fun regionCards(snapshots: List<DaySnapshot>, today0: LocalDate): List<Insight> {
        val recent = TrendsEngine.bucket(snapshots, window = TrendWindow.LAST30, endingAt = today0)
        val prior = TrendsEngine.priorBucket(snapshots, window = TrendWindow.LAST30, endingAt = today0) ?: emptyList()
        // "The 30 days before" is only said when the log reaches back that far.
        val priorStart = today0.minusDays((2 * windowDays - 1).toLong())
        val hasFullPrior = snapshots.any { it.day <= priorStart }

        fun days(bucket: List<DaySnapshot>, region: BodyRegion): List<DaySnapshot> =
            bucket.filter { snap -> snap.pain.any { it.region == region } }

        val ranked = BodyRegion.entries
            .map { it to days(recent, it) }
            .filter { it.second.size >= regionMinDays }
            .sortedWith(compareByDescending<Pair<BodyRegion, List<DaySnapshot>>> { it.second.size }.thenBy { it.first.raw })

        return ranked.take(regionLimit).map { (region, regionDays) ->
            val name = placeholder(region)
            val count = regionDays.size
            val before = days(prior, region).size
            val severities = regionDays.mapNotNull { snap ->
                snap.pain.filter { it.region == region }.mapNotNull { it.severity }.maxOrNull()
            }.map { it.toDouble() }

            var detail =
                if (hasFullPrior) {
                    loc(
                        "You marked this area on $count of the last $windowDays days and on $before of the $windowDays days before.",
                        "Du hast diesen Bereich an $count der letzten $windowDays Tage markiert und an $before der $windowDays Tage davor.",
                    )
                } else {
                    loc(
                        "You marked this area on $count of the last $windowDays days.",
                        "Du hast diesen Bereich an $count der letzten $windowDays Tage markiert.",
                    )
                }
            val mean = TrendsEngine.average(severities)
            if (severities.size >= TrendsEngine.minLoggedDays && mean != null) {
                detail += loc(
                    " The marked severity averaged ${TrendsEngine.format(mean)} across ${severities.size} days with a severity.",
                    " Die markierte Stärke lag im Schnitt bei ${TrendsEngine.format(mean)} (${severities.size} Tage mit Stärke).",
                )
            }
            Insight.derived(
                kind = InsightKind.TREND,
                window = TrendWindow.LAST30,
                signalKey = "pain.${region.raw}.frequency",
                headline = loc(
                    "$name: pain logged on $count of the last $windowDays days",
                    "$name: Schmerz an $count der letzten $windowDays Tage eingetragen",
                ),
                detail = detail,
                confidence = TrendsEngine.confidence(count),
                points = emptyList(),
                sampleSize = count,
            )
        }
    }

    // MARK: - Clots: logged on x of the last N bleeding days.

    /** At most one card. The bleeding days are those between the last suppression period and today: while a
     *  period is going on there are none, and breakthrough bleeding never counts. */
    fun clotCards(snapshots: List<DaySnapshot>, today0: LocalDate, suppression: Suppression): List<Insight> {
        val bleeding = snapshots.filter {
            it.flow != null && it.day <= today0 && !suppression.intersects(from = it.day, through = today0)
        }
        val recent = bleeding.takeLast(clotBleedingDays)
        val count = recent.count { it.clots }
        val total = recent.size
        if (total < clotMinBleedingDays || count < 1) return emptyList()

        // "The N bleeding days before" is only said when there are as many of them.
        val earlier = bleeding.dropLast(total).takeLast(total)
        val compares = earlier.size == total
        val earlierCount = earlier.count { it.clots }
        var detail =
            if (compares) {
                loc(
                    "You logged clots on $count of your last $total bleeding days and on $earlierCount of the $total bleeding days before.",
                    "Du hast Blutklümpchen an $count deiner letzten $total Blutungstage eingetragen und an $earlierCount der $total Blutungstage davor.",
                )
            } else {
                loc(
                    "You logged clots on $count of your last $total bleeding days.",
                    "Du hast Blutklümpchen an $count deiner letzten $total Blutungstage eingetragen.",
                )
            }
        // Absence is not 0: the other days are days without an entry, not days without clots.
        if (count < total || (compares && earlierCount < total)) {
            detail += loc(
                " On the other bleeding days, nothing was logged about clots.",
                " An den anderen Blutungstagen ist nichts zu Blutklümpchen eingetragen.",
            )
        }
        return listOf(
            Insight.derived(
                kind = InsightKind.TREND,
                window = TrendWindow.ALL_TIME,
                signalKey = "bleeding.clots.frequency",
                headline = loc(
                    "Clots logged on $count of the last $total bleeding days",
                    "Blutklümpchen an $count der letzten $total Blutungstage eingetragen",
                ),
                detail = detail,
                confidence = TrendsEngine.confidence(total),
                points = emptyList(),
                sampleSize = total,
            ),
        )
    }

    // MARK: - Sleep hours and activity minutes in bands.

    /** One band of a banded card: its wording in both languages. */
    class Band(val phraseEN: String, val phraseDE: String)

    private fun whole(value: Double): String = value.toInt().toString()

    fun bandCards(snapshots: List<DaySnapshot>): List<Insight> {
        val out = mutableListOf<Insight>()
        bandCard(
            snapshots, value = { it.sleepHours }, lower = sleepLowerHours, upper = sleepUpperHours,
            phrases = listOf(
                Band("under ${whole(sleepLowerHours)} hours of sleep", "unter ${whole(sleepLowerHours)} Stunden Schlaf"),
                Band(
                    "${whole(sleepLowerHours)} to ${whole(sleepUpperHours)} hours of sleep",
                    "${whole(sleepLowerHours)} bis ${whole(sleepUpperHours)} Stunden Schlaf",
                ),
                Band("over ${whole(sleepUpperHours)} hours of sleep", "über ${whole(sleepUpperHours)} Stunden Schlaf"),
            ),
            signalPrefix = "sleep.hours.bands", titleEN = "by hours of sleep", titleDE = "nach Schlafdauer",
        )?.let { out.add(it) }
        bandCard(
            snapshots, value = { it.activityMinutes }, lower = activityLowerMinutes, upper = activityUpperMinutes,
            phrases = listOf(
                Band("under ${whole(activityLowerMinutes)} minutes of activity", "unter ${whole(activityLowerMinutes)} Minuten Aktivität"),
                Band(
                    "${whole(activityLowerMinutes)} to ${whole(activityUpperMinutes)} minutes of activity",
                    "${whole(activityLowerMinutes)} bis ${whole(activityUpperMinutes)} Minuten Aktivität",
                ),
                Band("over ${whole(activityUpperMinutes)} minutes of activity", "über ${whole(activityUpperMinutes)} Minuten Aktivität"),
            ),
            signalPrefix = "activity.minutes.bands", titleEN = "by minutes of activity", titleDE = "nach Aktivitätsminuten",
        )?.let { out.add(it) }
        return out
    }

    /** The banded card for the symptom with the most severity readings on days that carry the value, or
     *  `null` when fewer than [bandMinCount] bands have [bandMinDays] days, or the band means lie within
     *  [bandMinSpread] of each other. */
    fun bandCard(
        snapshots: List<DaySnapshot>,
        value: (DaySnapshot) -> Double?,
        lower: Double,
        upper: Double,
        phrases: List<Band>,
        signalPrefix: String,
        titleEN: String,
        titleDE: String,
    ): Insight? {
        val withValue = snapshots.filter { value(it) != null }
        var best: Pair<SymptomType, Int>? = null
        for (candidate in SymptomType.entries) {
            val count = withValue.count { severity(it, candidate) != null }
            if (count <= 0) continue
            val current = best
            if (current == null) {
                best = candidate to count
            } else {
                val wins = if (count != current.second) count > current.second else candidate.raw < current.first.raw
                if (wins) best = candidate to count
            }
        }
        val type = best?.first ?: return null

        val bands = List(phrases.size) { mutableListOf<Double>() }
        for (snap in withValue) {
            val v = value(snap) ?: continue
            val s = severity(snap, type) ?: continue
            val index = if (v < lower) 0 else if (v <= upper) 1 else 2
            bands[index].add(s.toDouble())
        }
        val shown = bands.indices.filter { bands[it].size >= bandMinDays }
        if (shown.size < bandMinCount) return null
        val means = shown.map { TrendsEngine.average(bands[it]) ?: return null }
        val highest = means.maxOrNull() ?: return null
        val lowest = means.minOrNull() ?: return null
        if (highest - lowest < bandMinSpread) return null

        val label = TrendsEngine.displayName(type)
        val partsEN = shown.mapIndexed { position, band ->
            "${TrendsEngine.format(means[position])} across ${bands[band].size} days with ${phrases[band].phraseEN}"
        }
        val partsDE = shown.mapIndexed { position, band ->
            "bei ${TrendsEngine.format(means[position])} an ${bands[band].size} Tagen mit ${phrases[band].phraseDE}"
        }
        val smallest = shown.minOf { bands[it].size }
        return Insight.derived(
            kind = InsightKind.TREND,
            window = TrendWindow.ALL_TIME,
            signalKey = "$signalPrefix.symptom.${type.raw}",
            headline = loc("$label severity $titleEN", "$label: Stärke $titleDE"),
            detail = loc(
                "Average severity was ${joined(partsEN, "and")}. This describes your log; with this few days per group, " +
                    "the order can change as you log more.",
                "Die Stärke lag im Schnitt ${joined(partsDE, "und")}. Das beschreibt deine Einträge; bei so wenigen " +
                    "Tagen je Gruppe kann sich die Reihenfolge noch ändern.",
            ),
            confidence = if (smallest >= bandMediumDays) InsightConfidence.MEDIUM else InsightConfidence.LOW,
            points = emptyList(),
            sampleSize = shown.sumOf { bands[it].size },
        )
    }

    /** "a and b" / "a, b and c". */
    private fun joined(parts: List<String>, word: String): String =
        if (parts.size <= 1) parts.firstOrNull() ?: ""
        else parts.dropLast(1).joinToString(", ") + " $word " + parts.last()
}
