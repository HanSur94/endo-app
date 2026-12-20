// EndoInsights (:insights) — shared golden vectors (GitHub issue #54): the Kotlin side.
//
// Reads the SAME files as the Swift `GoldenVectorTests`: `EndoInsights/GoldenVectors/<name>.input.json`
// (day snapshots, the reference day, the optional run context) and `<name>.expected.json` (the insights
// the Swift engine returns for it, in English). Every field of every insight has to match, in order.
// The files are written by the Swift suite only (`ENDO_WRITE_GOLDEN=1 swift test --filter Golden`);
// see `EndoInsights/GoldenVectors/README.md`.
package com.endoapp.insights

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Assertions.fail
import org.junit.jupiter.api.Test
import java.io.File
import java.time.LocalDate
import java.util.Locale
import java.util.UUID

class GoldenVectorTests {

    private fun directory(): File {
        val root = System.getProperty("endo.repoRoot")
            ?: fail("System property endo.repoRoot is not set (android/insights/build.gradle.kts); run through Gradle.")
        val dir = File(root, "EndoInsights/GoldenVectors")
        assertTrue(dir.isDirectory, "no golden vectors at $dir")
        return dir
    }

    private fun JsonObject.string(key: String): String? = this[key]?.jsonPrimitive?.content
    private fun JsonObject.flag(key: String): Boolean = this[key]?.jsonPrimitive?.boolean ?: false

    private fun snapshot(json: JsonObject): DaySnapshot = DaySnapshot.of(
        day = LocalDate.parse(json.string("day")!!),
        symptoms = json["symptoms"]?.jsonArray.orEmpty().map { el ->
            val o = el.jsonObject
            SymptomPoint(SymptomType.entries.first { it.raw == o.string("type") }, o["severity"]?.jsonPrimitive?.int)
        },
        pain = json["pain"]?.jsonArray.orEmpty().map { el ->
            val o = el.jsonObject
            PainPoint(BodyRegion.entries.first { it.raw == o.string("region") }, o["severity"]?.jsonPrimitive?.int)
        },
        flow = json.string("flow")?.let { raw -> FlowIntensity.entries.first { it.raw == raw } },
        clots = json.flag("clots"),
        foodTags = json["foodTags"]?.jsonArray.orEmpty().map { el ->
            FoodTag.entries.first { it.raw == el.jsonPrimitive.content }
        },
        activityType = json.string("activityType")?.let { raw -> ActivityType.entries.first { it.raw == raw } },
        activityMinutes = json["activityMinutes"]?.jsonPrimitive?.double,
        activityIntensity = json.string("activityIntensity")?.let { raw -> ActivityIntensity.entries.first { it.raw == raw } },
        sleepHours = json["sleepHours"]?.jsonPrimitive?.double,
        sleepQuality = json.string("sleepQuality")?.let { raw -> SleepQuality.entries.first { it.raw == raw } },
        medicationsTaken = json["medicationsTaken"]?.jsonArray.orEmpty().map { UUID.fromString(it.jsonPrimitive.content) },
        tookPRN = json.flag("tookPRN"),
        stress = json["stress"]?.jsonPrimitive?.int,
        mood = json["mood"]?.jsonPrimitive?.int,
        hasNote = json.flag("hasNote"),
        suppressed = json.flag("suppressed"),
    )

    /** How a scenario is run. Mirrors the Swift `GoldenRunner`. */
    private fun run(input: JsonObject): List<Insight> {
        val contextJson = input["context"]?.jsonObject
        val context = InsightsContext(
            suppression = contextJson?.get("suppression")?.jsonArray?.map { el ->
                val o = el.jsonObject
                SuppressionPeriod(LocalDate.parse(o.string("start")!!), o.string("end")?.let { LocalDate.parse(it) })
            },
            medicationNames = contextJson?.get("medicationNames")?.jsonObject.orEmpty()
                .map { (id, name) -> UUID.fromString(id) to name.jsonPrimitive.content }.toMap(),
        )
        return InsightsEngine.insights(
            from = input["days"]!!.jsonArray.map { snapshot(it.jsonObject) },
            asOf = LocalDate.parse(input.string("today")!!),
            dismissed = input["dismissed"]?.jsonArray.orEmpty().map { it.jsonPrimitive.content }.toSet(),
            context = context,
        )
    }

    /** The context of a scenario is really read: without it the two suppression scenarios would differ. */
    @Test
    fun theSuppressionScenariosCarryTheirPeriods() {
        val withPeriods = directory().listFiles { f -> f.name.endsWith(".input.json") }!!.count { file ->
            Json.parseToJsonElement(file.readText()).jsonObject["context"]?.jsonObject?.containsKey("suppression") == true
        }
        assertTrue(withPeriods >= 2, "expected the two suppression-period scenarios, found $withPeriods")
    }

    /** One insight in the stored shape, as an ordered list of "field=value" lines. */
    private fun describe(insight: Insight): List<String> {
        val days = insight.points.map { it.date }.sorted()
        return listOf(
            "id=${insight.id}",
            "kind=${insight.kind.raw}",
            "window=${insight.window.raw}",
            "signalKey=${insight.signalKey}",
            "headline=${insight.headline}",
            "detail=${insight.detail}",
            "confidence=${insight.confidence.name.lowercase(Locale.ROOT)}",
            "sampleSize=${insight.sampleSize}",
            "isInsufficiencyNotice=${insight.isInsufficiencyNotice}",
            "points.count=${insight.points.size}",
            "points.sum=${String.format(Locale.ROOT, "%.6f", insight.points.sumOf { it.value })}",
            "points.first=${days.firstOrNull()}",
            "points.last=${days.lastOrNull()}",
        )
    }

    private fun describe(json: JsonObject): List<String> {
        val points = json["points"]!!.jsonObject
        return listOf(
            "id=${json.string("id")}",
            "kind=${json.string("kind")}",
            "window=${json.string("window")}",
            "signalKey=${json.string("signalKey")}",
            "headline=${json.string("headline")}",
            "detail=${json.string("detail")}",
            "confidence=${json.string("confidence")}",
            "sampleSize=${json["sampleSize"]!!.jsonPrimitive.int}",
            "isInsufficiencyNotice=${json.flag("isInsufficiencyNotice")}",
            "points.count=${points["count"]!!.jsonPrimitive.int}",
            "points.sum=${points.string("sum")}",
            "points.first=${points.string("first")}",
            "points.last=${points.string("last")}",
        )
    }

    @Test
    fun engineOutputMatchesTheStoredVectors() {
        val inputs = directory().listFiles { f -> f.name.endsWith(".input.json") }!!.sortedBy { it.name }
        assertTrue(inputs.isNotEmpty(), "no golden inputs found")
        for (file in inputs) {
            val name = file.name.removeSuffix(".input.json")
            val input = Json.parseToJsonElement(file.readText()).jsonObject
            val expected = Json.parseToJsonElement(File(file.parentFile, "$name.expected.json").readText())
                .jsonObject["insights"]!!.jsonArray.map { describe(it.jsonObject) }
            val actual = run(input).map { describe(it) }
            assertEquals(
                expected.map { it[3] }, actual.map { it[3] },
                "$name: the signal keys (and their order) differ from the Swift engine",
            )
            for (i in expected.indices) {
                assertEquals(expected[i].joinToString("\n"), actual[i].joinToString("\n"), "$name insight $i differs")
            }
        }
    }
}
