// EndoInsights (:insights) — the label tables of the Swift engine, read from its source, against the
// Kotlin engine in both languages. No Swift mirror.
//
// The shared golden vectors (`GoldenVectorTests`) compare whole insights in English and German, but twelve
// histories do not name every body region, activity or food tag. This guard closes that gap for the
// per-case label tables: it reads every `case .x: return loc("English", de: "Deutsch")` line of a Swift
// table and compares both strings with what the Kotlin engine returns for the same case. A German label
// changed on one side only fails here.
//
// Not compared: the English names of the Explore catalog (they differ between the platforms on purpose
// and are older than this guard; see PARITY.md). Their German names are compared.
package com.endoapp.insights

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Assertions.fail
import org.junit.jupiter.api.Test
import java.io.File

class GermanLabelDriftTests {

    private class Label(val case: String, val english: String?, val german: String)

    private fun swiftSource(name: String): String {
        val root = System.getProperty("endo.repoRoot")
            ?: fail("System property endo.repoRoot is not set (android/insights/build.gradle.kts); run through Gradle.")
        val file = File(root, "EndoInsights/Sources/EndoInsights/$name")
        assertTrue(file.isFile, "no Swift source at $file")
        return file.readText()
    }

    // `case .dairy:   return loc("dairy", de: "Milchprodukte")`, or `loc(tag.rawValue, de: "…")`.
    private val caseLine = Regex("""case \.(\w+):\s+return loc\((?:"([^"]*)"|tag\.rawValue), de: "([^"]*)"\)""")

    /** The label table that starts at [marker] and ends with the closing brace of that member. */
    private fun table(source: String, marker: String, expectedCases: Int): List<Label> {
        val start = source.indexOf(marker)
        assertTrue(start >= 0, "'$marker' not found in the Swift source")
        val rest = source.substring(start)
        val body = rest.substring(0, Regex("""\n {4}\}""").find(rest)?.range?.first ?: rest.length)
        val labels = caseLine.findAll(body).map { Label(it.groupValues[1], it.groups[2]?.value, it.groupValues[3]) }.toList()
        assertEquals(expectedCases, labels.size, "'$marker': the Swift table and the Kotlin enum differ in size")
        return labels
    }

    /** Both languages of one table, through [kotlin] (called with the Swift case name). */
    private fun assertTable(labels: List<Label>, what: String, kotlin: (String) -> String) {
        for (label in labels) {
            val english = label.english
            if (english != null) assertEquals(english, kotlin(label.case), "$what .${label.case} (English)")
            assertEquals(
                label.german, InsightLanguage.withLanguage(InsightLanguage.DE) { kotlin(label.case) },
                "$what .${label.case} (German)",
            )
        }
    }

    private fun symptom(raw: String) = SymptomType.entries.first { it.raw == raw }
    private fun region(raw: String) = BodyRegion.entries.first { it.raw == raw }
    private fun food(raw: String) = FoodTag.entries.first { it.raw == raw }
    private fun activity(raw: String) = ActivityType.entries.first { it.raw == raw }
    private fun phase(raw: String) = CyclePhase.entries.first { it.raw == raw }
    private fun window(raw: String) = TrendWindow.entries.first { it.raw == raw }

    @Test
    fun symptomAndRegionDisplayNames_matchTheSwiftTables() {
        val source = swiftSource("SnapshotEnums.swift")
        assertTable(table(source, "public enum SymptomType", SymptomType.entries.size), "SymptomType.displayName") {
            symptom(it).displayName
        }
        val regions = table(source, "public enum BodyRegion", BodyRegion.entries.size)
        assertTable(regions, "BodyRegion.displayName") { region(it).displayName }
        assertTable(regions, "ExploreSeriesCatalog.regionLabel") { ExploreSeriesCatalog.regionLabel(region(it)) }
    }

    @Test
    fun factorLabels_matchTheSwiftTables() {
        val source = swiftSource("Factor.swift")
        assertTable(table(source, "private func foodLabel", FoodTag.entries.size), "Factor.food") {
            Factor.Food(food(it)).displayLabel
        }
        assertTable(table(source, "private func activityLabel", ActivityType.entries.size), "Factor.activity") {
            Factor.Activity(activity(it)).displayLabel
        }
        // English adds the word "phase" to the phase label; German uses the label as it is.
        val phases = table(source, "private func phaseLabel", CyclePhase.entries.size)
        for (label in phases) {
            val factor = Factor.CyclePhaseFactor(phase(label.case))
            assertEquals("${label.english} phase", factor.displayLabel, "Factor.cyclePhase .${label.case} (English)")
            assertEquals(
                label.german, InsightLanguage.withLanguage(InsightLanguage.DE) { factor.displayLabel },
                "Factor.cyclePhase .${label.case} (German)",
            )
        }
    }

    @Test
    fun engineLabels_matchTheSwiftTables() {
        val trends = swiftSource("TrendsEngine.swift")
        assertTable(table(trends, "static func displayName", SymptomType.entries.size), "TrendsEngine.displayName") {
            TrendsEngine.displayName(symptom(it))
        }
        assertTable(table(trends, "static func windowPhrase", TrendWindow.entries.size), "TrendsEngine.windowPhrase") {
            TrendsEngine.windowPhrase(window(it))
        }
        // `.none` returns "" without `loc`, so the table holds the three worded directions.
        assertTable(table(trends, "static func directionPhrase", 3), "TrendsEngine.directionPhrase") { case ->
            TrendsEngine.directionPhrase(TrendsEngine.Direction.valueOf(case.uppercase()), TrendWindow.LAST7)
        }

        val mapper = swiftSource("CyclePhaseMapper.swift")
        assertTable(table(mapper, "static func displayName", SymptomType.entries.size), "CyclePhaseMapper.displayName") {
            CyclePhaseMapper.displayName(symptom(it))
        }
        assertTable(table(mapper, "static func phaseName", CyclePhase.entries.size), "CyclePhaseMapper.phaseName") {
            CyclePhaseMapper.phaseName(phase(it))
        }
    }

    /** The German sentence openers have no English side (`windowLead` is German only). */
    @Test
    fun germanWindowLead_matchesTheSwiftTable() {
        val source = swiftSource("TrendsEngine.swift")
        val start = source.indexOf("static func windowLead")
        assertTrue(start >= 0)
        val rest = source.substring(start)
        val body = rest.substring(0, Regex("""\n {4}\}""").find(rest)!!.range.first)
        val leads = Regex("""case \.(\w+):\s+return "([^"]*)"""").findAll(body).map { it.groupValues[1] to it.groupValues[2] }.toList()
        assertEquals(TrendWindow.entries.size, leads.size)
        for ((case, lead) in leads) assertEquals(lead, TrendsEngine.windowLead(window(case)), "windowLead .$case")
    }

    @Test
    fun exploreCatalog_germanNames_matchTheSwiftCatalog() {
        val foods = table(swiftSource("ExploreSeries.swift"), "private static func foodName", FoodTag.entries.size)
        val german = InsightLanguage.withLanguage(InsightLanguage.DE) { ExploreSeriesCatalog.all }.associateBy { it.id }
        for (label in foods) {
            assertEquals(label.german, german.getValue("food.${label.case}").displayName, "food.${label.case}")
            assertEquals(
                label.german, InsightLanguage.withLanguage(InsightLanguage.DE) { ExploreSeriesCatalog.foodLabel(food(label.case)) },
                "foodLabel .${label.case}",
            )
        }
        // "<symptom name>: Stärke" and "<region name>: Schmerzstärke", with the Swift display names.
        val enums = swiftSource("SnapshotEnums.swift")
        for (label in table(enums, "public enum SymptomType", SymptomType.entries.size)) {
            assertEquals("${label.german}: Stärke", german.getValue("symptom.${label.case}.severity").displayName)
        }
        for (label in table(enums, "public enum BodyRegion", BodyRegion.entries.size)) {
            assertEquals("${label.german}: Schmerzstärke", german.getValue("pain.${label.case}.severity").displayName)
        }
        // The singleton series and the units, as the Swift catalog writes them in German.
        val expected = mapOf(
            "sleep.hours" to ("Schlaf" to "Std."), "activity.minutes" to ("Aktivität" to "Min."), "stress" to ("Stress" to "von 10"),
            "mood" to ("Stimmung" to "von 5"), "bleeding.intensity" to ("Blutungsstärke" to ""), "bleeding.event" to ("Blutung" to ""),
            "clots" to ("Blutklümpchen" to ""), "prn" to ("Schmerzmittel bei Bedarf" to ""),
            "medication.taken" to ("Medikament genommen" to ""),
        )
        val catalogSource = swiftSource("ExploreSeries.swift")
        for ((id, nameAndUnit) in expected) {
            val series = german.getValue(id)
            assertEquals(nameAndUnit.first, series.displayName, id)
            assertEquals(nameAndUnit.second, series.unit, id)
            // The literal really is in the Swift catalog (so this table cannot drift from it unnoticed).
            assertTrue(catalogSource.contains("\"${nameAndUnit.first}\""), "'${nameAndUnit.first}' is not in ExploreSeries.swift")
            if (nameAndUnit.second.isNotEmpty()) {
                assertTrue(catalogSource.contains("\"${nameAndUnit.second}\""), "'${nameAndUnit.second}' is not in ExploreSeries.swift")
            }
        }
        assertEquals(SymptomType.entries.size + BodyRegion.entries.size + FoodTag.entries.size + expected.size, german.size)
    }
}
