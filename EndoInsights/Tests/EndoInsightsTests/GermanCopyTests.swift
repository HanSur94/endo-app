// EndoInsights — German copy (quick 261212-deu).
//
// The language changes WORDS only. These tests pin that: German and English runs over the same fixtures
// give the same insights (ids, signal keys, confidence, sample sizes, points) with different text, the
// German text passes the German gate, and the default language is still English.
import Testing
import Foundation
@testable import EndoInsights

@Suite("German insight copy")
struct GermanCopyTests {

    private static let today = Fixtures.day(0)

    /// Every fixture the English zero-forbidden-terms scan uses, so German is held to the same breadth.
    private static var fixtures: [[DaySnapshot]] {
        [
            Fixtures.risingPelvicPainFixture(), Fixtures.subThresholdFixture(), Fixtures.loggedZeroStressFixture(),
            Fixtures.unloggedStressFixture(), Fixtures.bleedingFixture(), Fixtures.suppressedNoBleedingFixture(),
            Fixtures.regularCycleFixture(), Fixtures.irregularCycleFixture(), Fixtures.underSampledCycleFixture(),
            Fixtures.strongAssociationFixture(), Fixtures.multipleComparisonFloodFixture(),
            Fixtures.suppressedUserCorrelationFixture(), Fixtures.beneficialAssociationFixture(),
            Fixtures.twoFactorsSameBleedingTargetFixture(), Fixtures.risingFlareFixture(),
            Fixtures.risingButUnderEvidenceFixture(), Fixtures.flatNoRiseFixture(),
        ]
    }

    private func insights(_ snapshots: [DaySnapshot], _ language: InsightLanguage) -> [Insight] {
        InsightLanguage.$override.withValue(language) {
            // Ungated candidates, so a sentence the gate would withhold is still looked at.
            TrendsEngine.trends(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
                + CyclePhaseMapper.insights(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
                + CorrelationEngine.insights(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
                + RecommendationsEngine.recommendations(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
                + FlareEngine.flareWarning(from: snapshots, asOf: Self.today, calendar: Fixtures.calendar)
        }
    }

    @Test func defaultLanguage_isEnglish() {
        #expect(InsightLanguage.current == .en)
        #expect(TrendsEngine.windowPhrase(.last7) == "in the last 7 days")
    }

    @Test func german_changesWordsOnly() {
        var compared = 0
        for snapshots in Self.fixtures {
            let en = insights(snapshots, .en)
            let de = insights(snapshots, .de)
            #expect(en.count == de.count)
            for (a, b) in zip(en, de) {
                #expect(a.id == b.id)
                #expect(a.signalKey == b.signalKey)
                #expect(a.kind == b.kind)
                #expect(a.confidence == b.confidence)
                #expect(a.sampleSize == b.sampleSize)
                #expect(a.points == b.points)
                #expect(a.headline != b.headline, "German headline equals the English one: \(a.headline)")
                #expect(a.detail != b.detail, "German detail equals the English one: \(a.detail)")
                compared += 1
            }
        }
        #expect(compared >= 20, "The comparison must cover a real number of insights (saw \(compared)).")
    }

    @Test func germanCopy_passesTheGermanGate_andSurvivesIt() {
        for snapshots in Self.fixtures {
            let de = insights(snapshots, .de)
            for insight in de {
                let hit = GermanForbiddenTerms.violation(in: insight.headline)
                    ?? GermanForbiddenTerms.violation(in: insight.detail)
                #expect(hit == nil, "'\(hit ?? "")' in: \(insight.headline) | \(insight.detail)")
            }
            // The gate itself must let German through: same survivors as in English.
            let gatedDE = InsightLanguage.$override.withValue(.de) { HonestyGate.applyReleaseScan(de, dismissed: []) }
            let gatedEN = HonestyGate.applyReleaseScan(insights(snapshots, .en), dismissed: [])
            #expect(gatedDE.map(\.signalKey) == gatedEN.map(\.signalKey))
        }
    }

    @Test func germanGate_withholdsAGermanClaim_andEnglishListsStayOffGermanText() {
        #expect(GermanForbiddenTerms.violation(in: "Koffein verursacht Schmerzen.") == "verursach")
        #expect(GermanForbiddenTerms.violation(in: "Du solltest Koffein meiden.") == "sollt")
        #expect(GermanForbiddenTerms.violation(in: "Ein Muster in deinen eigenen Daten.") == nil)
        #expect(GermanForbiddenTerms.violation(in: "Besprich es mit deinem Behandlungsteam.") == nil)
        InsightLanguage.$override.withValue(.de) {
            // "Muster" contains the English imperative "must"; in German it is not a finding.
            #expect(ForbiddenTerms.violation(in: "Ein Muster in deinen eigenen Daten.") == nil)
            #expect(ForbiddenTerms.violation(in: "Koffein verursacht Schmerzen.") != nil)
        }
    }

    @Test func germanSentences_readAsWritten() {
        InsightLanguage.$override.withValue(.de) {
            #expect(TrendsEngine.format(5.25) == "5,2" || TrendsEngine.format(5.25) == "5,3")
            #expect(TrendsEngine.windowPhrase(.last30) == "in den letzten 30 Tagen")
            #expect(RecommendationCopy.beneficialHeadline(factor: "Yoga / Dehnen")
                == "An Tagen mit dem Eintrag „Yoga / Dehnen“ geht es dir tendenziell besser – ein Muster in deinen eigenen Daten.")
            #expect(RecommendationCopy.moreOftenHeadline(target: "Blutung", factor: "Milchprodukte")
                == "Blutung: an Tagen mit dem Eintrag „Milchprodukte“ häufiger eingetragen – etwas, das du dir genauer ansehen könntest.")
            #expect(RecommendationCopy.lessOftenHeadline(target: "Blutung", factor: "Milchprodukte")
                == "Blutung: an Tagen mit dem Eintrag „Milchprodukte“ seltener eingetragen – ein Muster in deinen eigenen Daten.")
            #expect(SeriesNormalization.readout(6.5, kind: .continuousHours, unit: "Std.") == "6,5 Std.")
        }
    }

    @Test func exploreCatalog_hasTheSameSeriesInBothLanguages() {
        let en = ExploreSeriesCatalog.all
        let de = InsightLanguage.$override.withValue(.de) { ExploreSeriesCatalog.all }
        #expect(en.map(\.id) == de.map(\.id))
        #expect(en.map(\.scaleKind) == de.map(\.scaleKind))
        #expect(Set(de.map(\.displayName)).count == de.count, "German series names must be distinct.")
        #expect(de.first { $0.id == "sleep.hours" }?.displayName == "Schlaf")
        #expect(de.first { $0.id == "stress" }?.unit == "von 10")
        #expect(en.first { $0.id == "stress" }?.unit == "of 10")
        for series in de {
            #expect(GermanForbiddenTerms.violation(in: series.displayName) == nil, "\(series.displayName)")
        }
    }
}
