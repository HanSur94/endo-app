// EndoInsights (:insights) — shared golden vectors (GitHub issue #54): the Kotlin side.
//
// Reads the SAME files as the Swift `GoldenVectorTests`: `EndoInsights/GoldenVectors/<name>.input.json`
// (day snapshots, the reference day, the optional run context), `<name>.expected.json` (the insights
// the Swift engine returns for it, in English) and `<name>.expected.de.json` (the same run in German).
// Every field of every insight has to match, in order, in both languages.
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

    private fun inputs(): List<File> {
        val inputs = directory().listFiles { f -> f.name.endsWith(".input.json") }!!.sortedBy { it.name }
        assertTrue(inputs.isNotEmpty(), "no golden inputs found")
        return inputs
    }

    /** The stored insights of one scenario in one language, each as its "field=value" lines. */
    private fun stored(input: File, language: InsightLanguage): List<List<String>> {
        val name = input.name.removeSuffix(".input.json")
        val suffix = when (language) {
            InsightLanguage.EN -> "expected.json"
            InsightLanguage.DE -> "expected.de.json"
        }
        val file = File(input.parentFile, "$name.$suffix")
        assertTrue(file.isFile, "missing golden vector ${file.name}")
        return Json.parseToJsonElement(file.readText()).jsonObject["insights"]!!.jsonArray.map { describe(it.jsonObject) }
    }

    /** Runs every scenario in [language] and compares every field of every insight with the Swift file. */
    private fun assertEngineMatchesStoredVectors(language: InsightLanguage) {
        for (file in inputs()) {
            val label = "${file.name.removeSuffix(".input.json")} [$language]"
            val input = Json.parseToJsonElement(file.readText()).jsonObject
            val expected = stored(file, language)
            val actual = InsightLanguage.withLanguage(language) { run(input) }.map { describe(it) }
            assertEquals(
                expected.map { it[3] }, actual.map { it[3] },
                "$label: the signal keys (and their order) differ from the Swift engine",
            )
            for (i in expected.indices) {
                assertEquals(expected[i].joinToString("\n"), actual[i].joinToString("\n"), "$label insight $i differs")
            }
        }
    }

    @Test
    fun engineOutputMatchesTheStoredVectors() = assertEngineMatchesStoredVectors(InsightLanguage.EN)

    /** The same scenarios in German: the Kotlin engine has to write the Swift engine's German, byte for
     *  byte (words, quotes „…“, decimal comma), and let the same insights through the German gate. */
    @Test
    fun engineOutputMatchesTheStoredGermanVectors() = assertEngineMatchesStoredVectors(InsightLanguage.DE)

    /** The German files are real German runs: same insights as the English files, other words. */
    @Test
    fun germanVectorsDifferFromEnglishInWordsOnly() {
        var compared = 0
        for (file in inputs()) {
            val en = stored(file, InsightLanguage.EN)
            val de = stored(file, InsightLanguage.DE)
            assertEquals(en.size, de.size, "${file.name}: German and English hold a different number of insights")
            for ((a, b) in en.zip(de)) {
                // Lines 4 and 5 are the headline and the detail; everything else has to be equal.
                assertEquals(a.filterIndexed { i, _ -> i != 4 && i != 5 }, b.filterIndexed { i, _ -> i != 4 && i != 5 })
                assertTrue(a[4] != b[4], "${file.name}: German headline equals the English one (${a[4]})")
                compared += 1
            }
        }
        assertTrue(compared > 0, "no insight compared")
    }

    /** German writes the same number with a decimal comma, rounded the same way. */
    @Test
    fun oneDecimalFormat_inGerman_matchesSwiftOnExactTies() {
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            assertEquals("5,2", TrendsEngine.format(5.25))
            assertEquals("5,8", TrendsEngine.format(5.75))
            assertEquals("0,2", TrendsEngine.format(0.25))
            assertEquals("4,0", TrendsEngine.format(4.0))
            assertEquals("10,0", TrendsEngine.format(9.96))
        }
    }
}
