// EndoInsights (:insights) — German copy.
//
// The Kotlin mirror of `EndoInsights/Tests/EndoInsightsTests/GermanCopyTests.swift` (quick 261212-deu).
// The language changes WORDS only. These tests pin that: German and English runs over the same fixtures
// give the same insights (ids, signal keys, confidence, sample sizes, points) with different text, the
// German text passes the German gate, and the default language is still English.
//
// The last three cases have no Swift mirror: they pin the JVM scoping of the language
// (`InsightLanguage.withLanguage`, a thread-local standing in for Swift's task-local).
package com.endoapp.insights

import com.endoapp.insights.l10n.PolicyLanguage
import com.endoapp.insights.l10n.forLanguage
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class GermanCopyTests {

    private val today = Fixtures.day(0)

    /** Every fixture the English zero-forbidden-terms scan uses, so German is held to the same breadth. */
    private val fixtures: List<List<DaySnapshot>>
        get() = listOf(
            Fixtures.risingPelvicPainFixture(), Fixtures.subThresholdFixture(), Fixtures.loggedZeroStressFixture(),
            Fixtures.unloggedStressFixture(), Fixtures.bleedingFixture(), Fixtures.suppressedNoBleedingFixture(),
            Fixtures.regularCycleFixture(), Fixtures.irregularCycleFixture(), Fixtures.underSampledCycleFixture(),
            Fixtures.strongAssociationFixture(), Fixtures.multipleComparisonFloodFixture(),
            Fixtures.suppressedUserCorrelationFixture(), Fixtures.beneficialAssociationFixture(),
            Fixtures.twoFactorsSameBleedingTargetFixture(), Fixtures.risingFlareFixture(),
            Fixtures.risingButUnderEvidenceFixture(), Fixtures.flatNoRiseFixture(),
        )

    private fun insights(snapshots: List<DaySnapshot>, language: InsightLanguage): List<Insight> =
        InsightLanguage.withLanguage(language) {
            // Ungated candidates, so a sentence the gate would withhold is still looked at.
            TrendsEngine.trends(from = snapshots, asOf = today) +
                CyclePhaseMapper.insights(from = snapshots, asOf = today) +
                CorrelationEngine.insights(from = snapshots, asOf = today) +
                RecommendationsEngine.recommendations(from = snapshots, asOf = today) +
                FlareEngine.flareWarning(from = snapshots, asOf = today)
        }

    /** The German gate on its own: the shared policy (`l10n/claims-policy.de.json`), whatever the
     *  current language is. Stands where the Swift test calls `GermanForbiddenTerms.violation(in:)`. */
    private fun germanViolation(text: String): String? =
        ForbiddenTerms.forLanguage(PolicyLanguage.DE).violation(text)?.term

    @Test
    fun defaultLanguage_isEnglish() {
        assertEquals(InsightLanguage.EN, InsightLanguage.appDefault)
        assertEquals(InsightLanguage.EN, InsightLanguage.current)
        assertEquals("in the last 7 days", TrendsEngine.windowPhrase(TrendWindow.LAST7))
    }

    @Test
    fun german_changesWordsOnly() {
        var compared = 0
        for (snapshots in fixtures) {
            val en = insights(snapshots, InsightLanguage.EN)
            val de = insights(snapshots, InsightLanguage.DE)
            assertEquals(en.size, de.size)
            for ((a, b) in en.zip(de)) {
                assertEquals(a.id, b.id)
                assertEquals(a.signalKey, b.signalKey)
                assertEquals(a.kind, b.kind)
                assertEquals(a.confidence, b.confidence)
                assertEquals(a.sampleSize, b.sampleSize)
                assertEquals(a.points, b.points)
                assertNotEquals(a.headline, b.headline, "German headline equals the English one: ${a.headline}")
                assertNotEquals(a.detail, b.detail, "German detail equals the English one: ${a.detail}")
                compared += 1
            }
        }
        assertTrue(compared >= 20, "The comparison must cover a real number of insights (saw $compared).")
    }

    @Test
    fun germanCopy_passesTheGermanGate_andSurvivesIt() {
        for (snapshots in fixtures) {
            val de = insights(snapshots, InsightLanguage.DE)
            for (insight in de) {
                val hit = germanViolation(insight.headline) ?: germanViolation(insight.detail)
                assertNull(hit, "'$hit' in: ${insight.headline} | ${insight.detail}")
            }
            // The gate itself must let German through: same survivors as in English.
            val gatedDE = InsightLanguage.withLanguage(InsightLanguage.DE) { HonestyGate.applyReleaseScan(de, dismissed = emptySet()) }
            val gatedEN = HonestyGate.applyReleaseScan(insights(snapshots, InsightLanguage.EN), dismissed = emptySet())
            assertEquals(gatedEN.map { it.signalKey }, gatedDE.map { it.signalKey })
        }
    }

    @Test
    fun germanGate_withholdsAGermanClaim_andEnglishListsStayOffGermanText() {
        assertEquals("verursach", germanViolation("Koffein verursacht Schmerzen."))
        assertEquals("sollt", germanViolation("Du solltest Koffein meiden."))
        assertNull(germanViolation("Ein Muster in deinen eigenen Daten."))
        assertNull(germanViolation("Besprich es mit deinem Behandlungsteam."))
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            // "Muster" contains the English imperative "must"; in German it is not a finding.
            assertNull(ForbiddenTerms.violation("Ein Muster in deinen eigenen Daten."))
            assertNotNull(ForbiddenTerms.violation("Koffein verursacht Schmerzen."))
        }
        // In English the same call is the English substring scan, as before.
        assertEquals("must", ForbiddenTerms.violation("Ein Muster in deinen eigenen Daten."))
    }

    @Test
    fun germanSentences_readAsWritten() {
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            // 5.25 is an exact binary tie; both engines write it half-to-even (see GoldenVectorTests).
            assertEquals("5,2", TrendsEngine.format(5.25))
            assertEquals("in den letzten 30 Tagen", TrendsEngine.windowPhrase(TrendWindow.LAST30))
            assertEquals(
                "An Tagen mit dem Eintrag „Yoga / Dehnen“ geht es dir tendenziell besser – ein Muster in deinen eigenen Daten.",
                RecommendationCopy.beneficialHeadline(factor = "Yoga / Dehnen"),
            )
            assertEquals(
                "Blutung: an Tagen mit dem Eintrag „Milchprodukte“ häufiger eingetragen – etwas, das du dir genauer ansehen könntest.",
                RecommendationCopy.moreOftenHeadline(target = "Blutung", factor = "Milchprodukte"),
            )
            assertEquals(
                "Blutung: an Tagen mit dem Eintrag „Milchprodukte“ seltener eingetragen – ein Muster in deinen eigenen Daten.",
                RecommendationCopy.lessOftenHeadline(target = "Blutung", factor = "Milchprodukte"),
            )
            assertEquals("6,5 Std.", SeriesNormalization.readout(6.5, kind = ScaleKind.CONTINUOUS_HOURS, unit = "Std."))
        }
    }

    @Test
    fun exploreCatalog_hasTheSameSeriesInBothLanguages() {
        val en = ExploreSeriesCatalog.all
        val de = InsightLanguage.withLanguage(InsightLanguage.DE) { ExploreSeriesCatalog.all }
        assertEquals(en.map { it.id }, de.map { it.id })
        assertEquals(en.map { it.scaleKind }, de.map { it.scaleKind })
        assertEquals(de.size, de.map { it.displayName }.toSet().size, "German series names must be distinct.")
        assertEquals("Schlaf", de.first { it.id == "sleep.hours" }.displayName)
        assertEquals("von 10", de.first { it.id == "stress" }.unit)
        assertEquals("of 10", en.first { it.id == "stress" }.unit)
        for (series in de) {
            assertNull(germanViolation(series.displayName), series.displayName)
        }
    }

    // MARK: - The scope of the language on the JVM (no Swift mirror).

    @Test
    fun withLanguage_restoresThePreviousLanguage_alsoWhenTheBlockThrows() {
        assertEquals(InsightLanguage.EN, InsightLanguage.current)
        val thrown = assertThrows(IllegalStateException::class.java) {
            InsightLanguage.withLanguage(InsightLanguage.DE) {
                assertEquals(InsightLanguage.DE, InsightLanguage.current)
                error("stop inside the German scope")
            }
        }
        assertEquals("stop inside the German scope", thrown.message)
        assertEquals(InsightLanguage.EN, InsightLanguage.current, "The scope must end with the block, thrown or not.")

        // Nested scopes: the inner one hands back the outer language, not the default.
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            assertThrows(IllegalStateException::class.java) {
                InsightLanguage.withLanguage(InsightLanguage.EN) {
                    assertEquals(InsightLanguage.EN, InsightLanguage.current)
                    error("stop inside the nested scope")
                }
            }
            assertEquals(InsightLanguage.DE, InsightLanguage.current)
            assertEquals("Erschöpfung", TrendsEngine.displayName(SymptomType.FATIGUE))
        }
        assertEquals(InsightLanguage.EN, InsightLanguage.current)
        assertEquals("Fatigue", TrendsEngine.displayName(SymptomType.FATIGUE))
    }

    @Test
    fun withLanguage_returnsTheBlockValue_andStaysOnItsThread() {
        val seenElsewhere = arrayOfNulls<InsightLanguage>(1)
        val value = InsightLanguage.withLanguage(InsightLanguage.DE) {
            val other = Thread { seenElsewhere[0] = InsightLanguage.current }
            other.start()
            other.join()
            TrendsEngine.windowPhrase(TrendWindow.LAST7)
        }
        assertEquals("in den letzten 7 Tagen", value)
        assertEquals(InsightLanguage.EN, seenElsewhere[0], "A German scope on one thread must not change another thread.")
        assertEquals(InsightLanguage.appDefault, InsightLanguage.current)
    }

    @Test
    fun displayNames_followTheLanguageAtTheMomentTheyAreRead() {
        assertEquals("Pelvic / abdominal pain", SymptomType.PELVIC_PAIN.displayName)
        assertEquals("Lower back", BodyRegion.LOWER_BACK.displayName)
        assertEquals("Lower back", ExploreSeriesCatalog.regionLabel(BodyRegion.LOWER_BACK))
        assertEquals("Flare early-warning", FlareDriftGuard.packageSectionFlare)
        InsightLanguage.withLanguage(InsightLanguage.DE) {
            assertEquals("Unterleibs- / Bauchschmerzen", SymptomType.PELVIC_PAIN.displayName)
            assertEquals("Unterer Rücken", BodyRegion.LOWER_BACK.displayName)
            assertEquals("Unterer Rücken", ExploreSeriesCatalog.regionLabel(BodyRegion.LOWER_BACK))
            assertEquals("Milchprodukte", ExploreSeriesCatalog.foodLabel(FoodTag.DAIRY))
            assertEquals("Periodenschmerzen", CyclePhaseMapper.displayName(SymptomType.DYSMENORRHEA))
            assertEquals("Lutealphase", CyclePhaseMapper.phaseName(CyclePhase.LUTEAL))
            assertEquals("Hinweis auf einen möglichen Schub", FlareDriftGuard.packageSectionFlare)
            assertEquals("Unterleibs- / Bauchschmerzen: Stärke", ExploreSeriesCatalog.all.first { it.id == "symptom.pelvicPain.severity" }.displayName)
            assertEquals("Unterer Rücken: Schmerzstärke", ExploreSeriesCatalog.all.first { it.id == "pain.lowerBack.severity" }.displayName)
        }
        assertEquals("Dairy", ExploreSeriesCatalog.foodLabel(FoodTag.DAIRY))
    }
}
