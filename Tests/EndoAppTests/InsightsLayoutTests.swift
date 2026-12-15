// GitHub issue #45 — what the Insights screen shows first.
import Testing
import Foundation
import EndoInsights
@testable import EndoApp

@Suite("#45 Insights screen order")
struct InsightsLayoutTests {

    private func insight(
        _ key: String, kind: InsightKind = .correlation, confidence: InsightConfidence = .medium,
        sample: Int = 10, notice: Bool = false
    ) -> Insight {
        Insight.derived(
            kind: kind, window: .last30, signalKey: key,
            headline: "H \(key)", detail: "D", confidence: confidence,
            points: [], sampleSize: sample, isInsufficiencyNotice: notice)
    }

    @Test func ranking_isConfidenceThenLoggedDaysThenKey() {
        let ranked = InsightsLayout.ranked([
            insight("c", confidence: .low, sample: 99),
            insight("b", confidence: .high, sample: 10),
            insight("a", confidence: .high, sample: 10),
            insight("d", confidence: .high, sample: 30),
            insight("n", confidence: .high, sample: 500, notice: true),
        ])
        #expect(ranked.map(\.signalKey) == ["d", "a", "b", "c"], "Notices never rank.")
    }

    @Test func highlights_areThree_withTheEarlyWarningFirst() {
        let all = [
            insight("t1", kind: .trend, confidence: .high, sample: 60),
            insight("c1", confidence: .high, sample: 40),
            insight("c2", confidence: .medium, sample: 40),
            insight("f", kind: .flare, confidence: .low, sample: 21),
            insight("p", kind: .cyclePhase, confidence: .medium, sample: 90),
        ]
        #expect(InsightsLayout.highlights(all).map(\.signalKey) == ["f", "c1", "p"],
                "Early warning first, then patterns by strength; a plain count only fills what is left.")
    }

    @Test func highlights_nameAHeadlineOnce_andFallBackToTrends() {
        let sameA = Insight.derived(kind: .trend, window: .last7, signalKey: "t7", headline: "Same", detail: "D",
                                    confidence: .high, points: [], sampleSize: 30)
        let sameB = Insight.derived(kind: .trend, window: .last30, signalKey: "t30", headline: "Same", detail: "D",
                                    confidence: .high, points: [], sampleSize: 30)
        let picked = InsightsLayout.highlights([sameA, sameB, insight("t2", kind: .trend, confidence: .low)])
        #expect(picked.map(\.headline) == ["Same", "H t2"])
    }

    @Test func everyHighlight_isAmongTheVisibleCardsOfItsCategory() {
        // Ten correlations of mixed strength: the named ones must not be folded behind "Show all".
        let all = (0..<10).map { insight("c\($0)", confidence: $0 % 3 == 0 ? .high : .low, sample: 10 + $0) }
        let visible = InsightsLayout.visible(InsightsLayout.ranked(all, kind: .correlation), expanded: false)
        #expect(visible.count == InsightsLayout.collapsedLimit)
        for highlight in InsightsLayout.highlights(all) {
            #expect(visible.contains(highlight))
        }
        #expect(InsightsLayout.visible(InsightsLayout.ranked(all, kind: .correlation), expanded: true).count == 10)
    }

    @Test func aShortCategory_isNeverFolded() {
        let few = (0..<InsightsLayout.collapsedLimit).map { insight("c\($0)") }
        #expect(InsightsLayout.visible(InsightsLayout.ranked(few), expanded: false).count == few.count)
    }

    @Test func newMarks_compareWithTheLastVisit_andTheFirstVisitMarksNothing() {
        let now = [insight("a"), insight("b"), insight("n", notice: true)]
        #expect(InsightsLayout.newKeys(now, seen: nil).isEmpty, "On the first visit everything would be new.")
        #expect(InsightsLayout.newKeys(now, seen: ["a"]) == ["b"])

        let stored = InsightsLayout.encodeSeen(now)
        #expect(InsightsLayout.decodeSeen(stored) == ["a", "b"])
        #expect(InsightsLayout.decodeSeen(nil) == nil)
        #expect(InsightsLayout.newKeys(now, seen: InsightsLayout.decodeSeen(stored)).isEmpty)
    }

    @Test func foldedCategory_showsOneCardPerSignal_andOverviewCardsFirst() {
        func trend(_ key: String, _ window: TrendWindow, _ confidence: InsightConfidence) -> Insight {
            Insight.derived(kind: .trend, window: window, signalKey: key, headline: "H \(key) \(window.rawValue)",
                            detail: "D", confidence: confidence, points: [], sampleSize: 20)
        }
        let all = TrendWindow.allCases.map { trend("symptom.pelvicPain.frequency", $0, .high) }
            + TrendWindow.allCases.map { trend("symptom.fatigue.severity", $0, .high) }
            + [trend("symptom.pelvicPain.baseline", .allTime, .low), trend(InsightSignal.changes, .last7, .low)]
        let ranked = InsightsLayout.ranked(all, kind: .trend)
        let folded = InsightsLayout.visible(ranked, expanded: false)
        #expect(folded.map(\.signalKey) == [
            InsightSignal.changes, "symptom.pelvicPain.baseline", "symptom.fatigue.severity", "symptom.pelvicPain.frequency",
        ])
        #expect(InsightsLayout.visible(ranked, expanded: true).count == 10)
        #expect(Set(InsightsLayout.highlights(all).map(\.signalKey)).count == 3, "A signal is named once at the top.")
    }

    @Test func notices_areCountedOnce_notRankedOrShownAsCards() {
        let all = [insight("a"), insight("n1", notice: true), insight("n2", kind: .flare, notice: true)]
        #expect(InsightsLayout.notices(all).count == 2)
        let sameSignalTwice = all + [Insight.derived(kind: .trend, window: .last7, signalKey: "n1", headline: "H", detail: "D",
                                                     confidence: .none, points: [], sampleSize: 1, isInsufficiencyNotice: true)]
        #expect(InsightsLayout.pendingCount(sameSignalTwice) == 2, "The same notice over two windows counts once.")
        #expect(InsightsLayout.ranked(all, kind: .flare).isEmpty)
    }
}
