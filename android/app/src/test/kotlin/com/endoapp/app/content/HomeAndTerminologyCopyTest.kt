package com.endoapp.app.content

import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.domain.Greeting
import com.endoapp.app.domain.HomeDaySummary
import com.endoapp.app.terminology.BleedingTerm
import com.endoapp.insights.FlowIntensity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** Home and terminology copy: the sentences they build, and the iOS wording in both languages. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class HomeAndTerminologyCopyTest {

    private val catalog: String by lazy {
        val root = File(System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set"))
        File(root, "Sources/EndoApp/Resources/Localizable.xcstrings").readText()
    }

    /** The iOS German of an English key; fails when iOS no longer has the key. */
    private fun iosGerman(english: String): String {
        val key = "\"" + english.replace("\"", "\\\"") + "\" : {"
        assertTrue("iOS catalog has \"$english\"", catalog.contains(key))
        return catalog.substringAfter(key).substringAfter("\"de\" : {").substringAfter("\"value\" : \"").substringBefore("\"\n")
    }

    private fun install() = AppStrings.install(ApplicationProvider.getApplicationContext())

    /** Android text to iOS key, for every line that is the same sentence on both. */
    private fun sharedWithIos(): Map<String, String> = mapOf(
        HomeCopy.greeting(Greeting.MORNING) to "Good morning",
        HomeCopy.greeting(Greeting.AFTERNOON) to "Good afternoon",
        HomeCopy.greeting(Greeting.EVENING) to "Good evening",
        HomeCopy.greeting(Greeting.NIGHT) to "Hello",
        HomeCopy.CYCLE_CHIP to "Estimate from your cycles",
        HomeCopy.CYCLE_WINDOW_WITHHELD to "Not enough regular cycles yet for an estimated window.",
        HomeCopy.CHECK_IN_BODY to "A quick check-in keeps your patterns rich and personal.",
        HomeCopy.OPEN_EDITOR to "Open the detailed editor",
        HomeCopy.TEASER_CHIP to "Not medical advice",
        HomeCopy.TEASER_TITLE to "Your patterns build over time",
        HomeCopy.TEASER_BODY to "As you log, the Insights tab surfaces trends and possible associations in your own data.",
        HomeCopy.HISTORY to "History",
        HomeCopy.SHOW_EARLIER to "Show earlier days",
        HomeCopy.NOTE_ONLY to "Note only",
        HomeCopy.LOAD_FAILED to "Couldn't load this day",
        TrackingCopy.LOG_TODAY_CTA to "Log today",
        TerminologyCopy.PRONOUNS to "Pronouns (optional)",
        TerminologyCopy.DISPLAY_NAME to "Display name (optional)",
        SettingsCopy.HOME_SECTION to "Home screen",
    )

    @Test
    fun englishIsTheIosEnglish() {
        for ((text, key) in sharedWithIos()) assertEquals(key, text)
    }

    @Test
    @Config(sdk = [34], qualifiers = "de")
    fun germanIsTheIosGerman() {
        install()
        for ((text, key) in sharedWithIos()) assertEquals(iosGerman(key), text)
        // The two English lines that differ (the claims scan) carry the iOS German all the same.
        assertEquals(iosGerman("Take a moment for today"), HomeCopy.CHECK_IN_TITLE)
        assertEquals(iosGerman("How OpenEndo refers to things").replace("OpenEndo", "Endo-App"), TerminologyCopy.SECTION)
        assertEquals("Noch keine Tage eingetragen. Mit „Heute eintragen“ geht es los.", HomeCopy.HISTORY_EMPTY)
    }

    @Test
    fun summaryLine_namesOnlyWhatIsThere() {
        assertEquals("Note only", HomeCopy.summaryLine(HomeDaySummary(), BleedingTerm.BLEEDING))
        assertEquals("1 symptom", HomeCopy.summaryLine(HomeDaySummary(symptomCount = 1), BleedingTerm.BLEEDING))
        assertEquals(
            "3 symptoms · period: light · 1 feeling",
            HomeCopy.summaryLine(HomeDaySummary(3, FlowIntensity.LIGHT, 1), BleedingTerm.PERIOD),
        )
        assertEquals("2 feelings", HomeCopy.summaryLine(HomeDaySummary(feelingCount = 2), BleedingTerm.BLEEDING))
    }

    @Test
    @Config(sdk = [34], qualifiers = "de")
    fun summaryLine_german_keepsTheCapitals() {
        install()
        assertEquals(
            "1 Symptom · Periode: ${TrackingCopy.flowIntensityLabels.getValue(FlowIntensity.LIGHT)} · 2 Gefühle",
            HomeCopy.summaryLine(HomeDaySummary(1, FlowIntensity.LIGHT, 2), BleedingTerm.PERIOD),
        )
        assertEquals("Blutung", TerminologyCopy.noun(BleedingTerm.BLEEDING))
        assertTrue(OnboardingCopy.welcomeBody(BleedingTerm.PERIOD).contains("um deine Periode, deine Symptome"))
    }

    @Test
    fun theWelcomeSentenceUsesTheChosenWord() {
        assertEquals(
            "A calm, private place to track your menstruation, symptoms, and cycle — and to slowly make sense of your own patterns, at your own pace.",
            OnboardingCopy.welcomeBody(BleedingTerm.MENSTRUATION),
        )
    }

    @Test
    fun bothSourcesAreRegisteredForTheClaimsScans() {
        assertTrue(HomeCopy in CopyAuditRegistry.sources && TerminologyCopy in CopyAuditRegistry.sources)
    }

    /** A phone in a language the app has no texts for shows English, and counts the English way: Russian
     *  alone would pick the "one" form for 21, French for 0. */
    @Test
    @Config(sdk = [34], qualifiers = "ru")
    fun counting_followsTheLanguageOfTheText_notOfThePhone() {
        install()
        assertEquals("21 days logged", ProgressCopy.totalLine(21))
        assertEquals("1 day logged", ProgressCopy.totalLine(1))
    }

    @Test
    @Config(sdk = [34], qualifiers = "fr")
    fun counting_zero_onAFrenchPhone() {
        install()
        assertEquals("0 days logged", ProgressCopy.totalLine(0))
    }
}
