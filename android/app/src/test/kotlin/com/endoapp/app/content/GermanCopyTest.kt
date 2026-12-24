package com.endoapp.app.content

import android.content.Context
import android.content.res.Configuration
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.designsystem.BloomTheme
import com.endoapp.app.l10n.L10nSourceRegistry
import com.endoapp.app.l10n.L10nString
import com.endoapp.app.ui.explore.ExploreMode
import com.endoapp.app.ui.explore.ExploreRange
import com.endoapp.app.ui.onboarding.OnboardingScreen
import com.endoapp.app.ui.shell.ConsentedTab
import com.endoapp.insights.InsightLanguage
import com.endoapp.insights.SymptomType
import com.endoapp.insights.TrendWindow
import com.endoapp.insights.TrendsEngine
import com.endoapp.insights.l10n.PolicyLanguage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.util.Locale

/**
 * The app in German (issue #52): the German counterpart of `CopyAuditTest`, run with the device language
 * set to German (`qualifiers = "de"`).
 *
 * `CopyAuditTest` scans what the copy objects render in English with the English lists. Here the SAME
 * registry renders German, and every string goes through the German claims policy and the register check
 * (`L10nSourceRegistry.auditFindings`, the helper `L10nAuditTest` uses). This covers what the file scan
 * cannot: sentences built from a template and arguments.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "de")
class GermanCopyTest {

    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun copyObjectsRenderGerman() {
        assertEquals("de", AppStrings.languageTag)
        assertEquals("Einblicke", ShellCopy.TAB_INSIGHTS)
        assertEquals("Nicht eingetragen", TrackingCopy.NOT_LOGGED)
        assertEquals("Stärke 7 von 10", TrackingCopy.severityStateDescription(7))
        assertEquals("Seite 2 von 5", ReportCopy.pageNumber(2, 5))
        assertEquals("Erschöpfung", TrackingCopy.symptomLabels.getValue(SymptomType.FATIGUE))
        assertEquals(SymptomType.entries.size, TrackingCopy.symptomLabels.values.toSet().size)
    }

    @Test
    fun enumLabelsFollowALanguageChangeWhileTheAppRuns() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val english = Configuration(context.resources.configuration).apply { setLocale(Locale.ENGLISH) }
        try {
            AppStrings.install(context.createConfigurationContext(english))
            assertEquals(listOf("Log", "Insights", "Explore"), ConsentedTab.entries.map { it.label })
            val before = (ExploreMode.entries.map { it.label } + ExploreRange.entries.map { it.label })
            AppStrings.install(context)
            assertEquals(listOf("Tagebuch", "Einblicke", "Entdecken"), ConsentedTab.entries.map { it.label })
            val after = (ExploreMode.entries.map { it.label } + ExploreRange.entries.map { it.label })
            before.zip(after).forEach { (en, de) -> assertNotEquals(en, de) }
        } finally {
            AppStrings.install(context)
        }
    }

    @Test
    fun insightsEngineFollowsTheAppLanguage() {
        assertEquals(InsightLanguage.DE, AppStrings.insightLanguage)
        assertEquals(InsightLanguage.DE, InsightLanguage.appDefault)
        assertEquals("in den letzten 7 Tagen", TrendsEngine.windowPhrase(TrendWindow.LAST7))
    }

    @Test
    fun datesAreWrittenTheGermanWay() {
        val day = LocalDate.of(2026, 12, 5)
        assertEquals("5. Dezember", day.format(DateFormats.monthDayLong))
        assertTrue(day.format(DateFormats.monthDayYear).startsWith("5. Dez"))
        assertTrue(day.format(DateFormats.monthDayYear).endsWith("2026"))
    }

    @Test
    fun everyRenderedGermanStringPassesTheGermanPolicy() {
        val rendered = CopyAuditRegistry.sources
            .filterNot { it === StoreListingCopy } // the store listing is English only (no German listing yet)
            .flatMap { source ->
                source.auditableStrings.mapIndexed { i, text ->
                    L10nString(PolicyLanguage.DE, text, "${source::class.simpleName}[$i]")
                }
            }
        assertTrue("the German catalog must be a real size (saw ${rendered.size})", rendered.size >= 350)
        val findings = L10nSourceRegistry.auditFindings(rendered)
        assertTrue("German copy with a forbidden claim or the wrong register:\n" + findings.joinToString("\n"), findings.isEmpty())
    }

    @Test
    fun theGermanAuditIsNotVacuous() {
        val planted = listOf(L10nString(PolicyLanguage.DE, "Die App erkennt Schübe.", "planted"))
        assertEquals(1, L10nSourceRegistry.auditFindings(planted).size)
    }

    @Test
    fun legalTextsThatWaitForReviewStayEnglish() {
        // No German legal wording that nobody has reviewed (issue #57): these stay English in a German app.
        assertTrue(OnboardingCopy.CONSENT_EXPLAINER.startsWith("Endo-App works only after you consent"))
        assertTrue(WithdrawConsentCopy.BODY.startsWith("You'll return to the welcome screen"))
        assertTrue(PrivacyPolicyText.body.startsWith("Your privacy is the whole point."))
        // The disclaimer reuses the iOS German draft.
        assertNotEquals(Disclaimer.text, Disclaimer.localized)
        assertTrue(Disclaimer.localized.contains("kein Medizinprodukt"))
    }

    @Test
    fun onboardingScreenIsShownInGerman() {
        composeRule.setContent {
            BloomTheme { OnboardingScreen(onConsent = {}, onDecline = {}) }
        }
        composeRule.onNodeWithText("Willkommen bei Endo-App").assertIsDisplayed()
        composeRule.onNodeWithText("Ich willige ein").assertExists()
        composeRule.onNodeWithText(Disclaimer.localized).assertExists()
    }
}
