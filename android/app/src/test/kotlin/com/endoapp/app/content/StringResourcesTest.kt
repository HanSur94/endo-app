package com.endoapp.app.content

import com.endoapp.app.l10n.AndroidString
import com.endoapp.app.l10n.AndroidStringResources
import com.endoapp.app.l10n.L10nSourceRegistry
import com.endoapp.insights.l10n.GlossaryVerdict
import com.endoapp.insights.l10n.PolicyLanguage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The audits of the string resource FILES (issue #52): `res/values/strings.xml` (English) and
 * `res/values-de/strings.xml` (German).
 *
 * `CopyAuditTest` scans what the copy objects render. This test scans the files themselves, so a string
 * that no copy object lists is still held to the claims policy. The German file is also registered in
 * `L10nSourceRegistry`, which puts every German value through the German policy and the register
 * (`L10nAuditTest`); here the two files are compared with each other.
 */
class StringResourcesTest {

    private val root: File get() = L10nSourceRegistry.repoRoot()
    private val english get() = AndroidStringResources.english(root)
    private val german get() = AndroidStringResources.german(root)

    /** Legal and disclaimer texts: exempt from the claims scans, each pinned by a must-contain test. */
    private val legalKeys = setOf("legal_disclaimer", "legal_report_footer", "legal_withdraw_body")

    /** English only, on purpose. The two legal texts wait for the legal review (issue #57): the app does
     *  not ship German legal wording nobody has reviewed. The third is a symbol. */
    private val englishOnlyKeys = setOf("onboarding_consent_explainer", "legal_withdraw_body", "tracking_unset_readout")

    // The English scan, the same token lists `CopyAuditTest` uses.
    private fun firstForbiddenEnglishToken(text: String): String? {
        val lowered = text.lowercase()
        return (ClaimsPolicy.causal + ClaimsPolicy.imperative + ClaimsPolicy.alarmist +
            ClaimsPolicy.forbiddenGenderedTokens + ClaimsPolicy.forbiddenPrecisionTokens)
            .firstOrNull { lowered.contains(it.lowercase()) }
    }

    @Test
    fun bothFilesAreRealAndLarge() {
        assertTrue("strings.xml must hold the app's copy (saw ${english.size})", english.size >= 380)
        assertTrue("values-de/strings.xml must hold the German copy (saw ${german.size})", german.size >= 380)
        assertEquals("duplicate English key", english.size, english.map { it.name }.toSet().size)
        assertEquals("duplicate German key", german.size, german.map { it.name }.toSet().size)
    }

    @Test
    fun everyTranslatableEnglishStringHasAGermanOne_andNothingElseDoes() {
        val expected = english.filter { it.translatable }.map { it.name }.toSet()
        val actual = german.map { it.name }.toSet()
        assertEquals("English strings without German", emptySet<String>(), expected - actual)
        assertEquals("German strings without an English source (or marked English only)", emptySet<String>(), actual - expected)
    }

    @Test
    fun theEnglishOnlyListIsPinned() {
        assertEquals(englishOnlyKeys, english.filterNot { it.translatable }.map { it.name }.toSet())
    }

    @Test
    fun theLegalExemptionListIsPinned() {
        val legal = english.map { it.name }.filter { it.startsWith(AndroidStringResources.LEGAL_PREFIX) }.toSet()
        assertEquals("Only these keys may be exempt from the claims scan", legalKeys, legal)
    }

    @Test
    fun germanIsNotACopyOfEnglish() {
        val en = english.associate { it.name to it.value }
        // Words that are the same in both languages, brand names and patterns without letters.
        val same = german.filter { en[it.name] == it.value }.map { it.name }.toSet()
        val allowed = setOf(
            "tracking_severity_readout", "tracking_activity_type_cardio", "tracking_activity_type_pilates",
            "tracking_mood_3", "tracking_sleep_quality_okay", "settings_med_name",
            "checkin_section_stress", "daylog_section_stress", "report_lifestyle_stress", "report_symptoms_col_symptom",
            // Animal names that are the same word in German, and a date pattern without words.
            "companion_name_hamster", "companion_name_otter", "companion_name_capybara", "companion_name_koala",
            "date_pattern_month_year",
            // The formal word is the same in both languages (l10n/glossary.json).
            "terminology_menstruation",
        )
        assertEquals("German values identical to English (translate them or allow them here)", emptySet<String>(), same - allowed)
    }

    @Test
    fun formatSpecifiersMatchBetweenTheLanguages() {
        val en = english.associate { it.name to it.value }
        for (entry in german) {
            assertEquals(
                "${entry.name}: the German text must carry the same format specifiers as the English one",
                AndroidStringResources.specifiers(en.getValue(entry.name)),
                AndroidStringResources.specifiers(entry.value),
            )
        }
    }

    @Test
    fun noPercentSignOutsideAFormatSpecifier() {
        for (entry in english + german) {
            assertFalse(
                "${entry.name}: a percent sign reads as a precision claim (D-11)",
                AndroidStringResources.withoutFormatSpecifiers(entry.value).contains("%"),
            )
        }
    }

    /** "Sheep" contains the letters of a gendered pronoun. It is an animal's name; the scan is a plain
     *  substring scan, so this one key is let through, and only for that one token (pinned below). */
    private val animalNameKeys = setOf("companion_name_sheep")

    @Test
    fun theOneScanExceptionIsAnAnimalName() {
        val en = english.associate { it.name to it.value }
        assertEquals("Sheep", en.getValue("companion_name_sheep"))
        assertEquals("she", firstForbiddenEnglishToken("Sheep"))
        assertNull(firstForbiddenEnglishToken("eep"))
    }

    @Test
    fun everyEnglishStringPassesTheEnglishClaimsScan() {
        for (entry in english.filterNot { it.name in legalKeys || it.name in animalNameKeys }) {
            val hit = firstForbiddenEnglishToken(AndroidStringResources.withoutFormatSpecifiers(entry.value))
            assertNull("${entry.name} \"${entry.value}\" contains the forbidden token \"$hit\"", hit)
        }
    }

    @Test
    fun theEnglishScanIsNotVacuous() {
        assertNotNull(firstForbiddenEnglishToken("this will diagnose your flare"))
        // The exempt texts really are the ones the scan would stop.
        val en = english.associate { it.name to it.value }
        assertNotNull(firstForbiddenEnglishToken(en.getValue("legal_disclaimer")))
        assertNotNull(firstForbiddenEnglishToken(en.getValue("legal_report_footer")))
    }

    @Test
    fun theLegalTextsCarryTheirFraming() {
        val en = english.associate { it.name to it.value }
        val de = german.associate { it.name to it.value }
        assertEquals("The English disclaimer resource is Disclaimer.text, word for word", Disclaimer.text, en.getValue("legal_disclaimer"))
        assertTrue(de.getValue("legal_disclaimer").contains("keine medizinische Beratung"))
        assertTrue(de.getValue("legal_disclaimer").contains("kein Medizinprodukt"))
        assertTrue(en.getValue("legal_report_footer").lowercase().contains("not diagnostic"))
        assertTrue(de.getValue("legal_report_footer").contains("keine Diagnose"))
    }

    @Test
    fun germanFollowsTheGlossary() {
        val glossary = L10nSourceRegistry.glossary(root)
        val en = english.associate { it.name to it.value }
        val findings = german.filterNot { it.name in legalKeys }.mapNotNull { entry ->
            val verdict = glossary.conformance(
                AndroidStringResources.withoutFormatSpecifiers(en.getValue(entry.name)),
                PolicyLanguage.DE,
                AndroidStringResources.withoutFormatSpecifiers(entry.value),
            )
            if (verdict == GlossaryVerdict.Pass) null else "${entry.name}: \"${entry.value}\" → $verdict"
        }
        assertTrue("German strings that do not follow l10n/glossary.json:\n" + findings.joinToString("\n"), findings.isEmpty())
    }

    @Test
    fun theGermanFileIsRegisteredForTheGermanAudit() {
        val strings = L10nSourceRegistry.collect(root).filter { it.origin.startsWith("values-de/strings.xml#") }
        assertEquals(
            "Every German value except the legal ones goes through L10nAuditTest",
            german.size - german.count { it.name in legalKeys },
            strings.size,
        )
        // Red-capable: a forbidden German claim in this file's shape is reported by the same helper.
        val planted = strings.first().copy(text = "Die App erkennt Schübe.")
        assertTrue(L10nSourceRegistry.auditFindings(listOf(planted), root).isNotEmpty())
    }

    @Test
    fun everyKeyIsUsedByTheCode() {
        val sources = File(root, "android/app/src/main/kotlin").walkTopDown().filter { it.extension == "kt" }
            .joinToString("\n") { it.readText() }
        val unused = english.map { it.codeReference }.distinct().filterNot { sources.contains(Regex(Regex.escape(it) + "\\b")) }
        assertEquals("String resources no Kotlin code reads", emptyList<String>(), unused)
    }

    @Test
    fun readerSeesEveryPluralItem_andRefusesOtherElements() {
        fun read(body: String): List<AndroidString> {
            val file = File.createTempFile("strings", ".xml")
            try {
                file.writeText("<resources>$body</resources>")
                return AndroidStringResources.read(file)
            } finally {
                file.delete()
            }
        }
        val items = read("""<plurals name="p"><item quantity="one">%1${'$'}d day</item><item quantity="other">%1${'$'}d days</item></plurals>""")
        assertEquals(listOf("p#one", "p#other"), items.map { it.name })
        assertEquals("R.plurals.p", items.first().codeReference)
        // The planted claim sits in ONE quantity only, and is still found.
        val planted = read("""<plurals name="p"><item quantity="one">fine</item><item quantity="other">this will diagnose</item></plurals>""")
        assertEquals(listOf(null, "will"), planted.map { firstForbiddenEnglishToken(it.value) })
        for (body in listOf("""<string-array name="a"><item>x</item></string-array>""", """<plurals name="p"/>""", """<plurals name="p"><item>x</item></plurals>""")) {
            assertThrows(AssertionError::class.java) { read(body) }
        }
    }

    @Test
    fun pluralsHaveTheTwoFormsEnglishAndGermanNeed() {
        for (entries in listOf(english, german)) {
            val forms = entries.filter { '#' in it.name }.groupBy({ it.name.substringBefore('#') }, { it.name.substringAfter('#') })
            assertTrue("the plurals are read", forms.isNotEmpty())
            for ((name, quantities) in forms) assertEquals(name, setOf("one", "other"), quantities.toSet())
        }
    }

    @Test
    fun readerUndoesTheAndroidEscapes() {
        assertEquals("don't \"say\"\nit", AndroidStringResources.unescape("""don\'t \"say\"\nit"""))
        assertEquals(listOf("%1\$d", "%2\$s"), AndroidStringResources.specifiers("%2\$s on %1\$d"))
        assertEquals("0 of 0", AndroidStringResources.withoutFormatSpecifiers("%1\$d of %2\$d"))
    }
}
