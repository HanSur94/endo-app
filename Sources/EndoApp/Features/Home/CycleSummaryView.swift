// Requirement: CYCL-02 / CYCL-03 / CYCL-04 — the home cycle-summary slot (D-08/D-09/D-10).
//
// Fills HomeView's reserved `home.cycleSummary` slot. It reads `Repository.bleedingDays()` +
// `isSuppressed()`, feeds them into the PURE `CycleMath.summarize(...today: .now)` (Plan 03), and
// renders exactly three states — NEVER a single hard date, NEVER a 28-based default (the
// no-phantom-cycle contract):
//
//   1. suppressed         → ONLY a neutral "cycle tracking is off" line (`home.cycleSummary.suppressed`);
//                            no cycle-day, no range, no phase.
//   2. !hasEnoughData     → "not enough data yet" (`home.cycleSummary.notEnoughData`).
//   3. derived            → cycle-day + a next-period date RANGE + a plain-language confidence word.
//
// Copy posture (D-14 / Pitfall 5): the cycle noun resolves through `Terminology`; every fixed string
// lives in the auditable `CycleSummaryCopy` surface, scanned by CopyAuditTests against
// `ClaimsPolicy.forbiddenVerbs` / `forbiddenGenderedTokens` and for hard single-date phrasing. The
// next-period estimate is formatted as a DATE RANGE (never a single date) and confidence as a plain
// word ("strong/medium/low confidence" — never "predicted").
//
// MV pattern (D-12): NO ViewModel — the view builds a SwiftDataRepository from the injected context.
import SwiftUI
import SwiftData

/// The fixed (non-data) copy this view can render. Centralized so CopyAuditTests can scan it as one
/// auditable surface (mirrors the Domain `plainLabel` audit). NO medical-purpose verb, NO gendered
/// token, NO hard single-date phrasing.
enum CycleSummaryCopy {
    static let suppressed = String(localized: "Cycle tracking is off.")
    static let notEnoughData = String(localized: "Not enough data yet to estimate your cycle.")
    static let cycleDayPrefix = String(localized: "Cycle day")
    static let nextWindowLabel = String(localized: "Estimated next window")
    static let basisNote = String(localized: "Based on your logs.")
    /// Shown in place of the date range when the cycles vary so much that the window would span more
    /// than two weeks (`CycleMath.maxUsefulWindowDays`, issue #44).
    static let windowWithheld = String(localized: "Not enough regular cycles yet for an estimated window.")

    static func confidenceWord(_ confidence: Confidence) -> String {
        // NB: avoid "higher"/"lower" — they contain the gendered substring "her" (ClaimsPolicy).
        switch confidence {
        case .high:   return String(localized: "strong confidence")
        case .medium: return String(localized: "medium confidence")
        case .low:    return String(localized: "low confidence")
        case .none:   return String(localized: "low confidence")
        }
    }

    /// Every fixed string this view can show — the surface CopyAuditTests scans.
    static var auditableStrings: [String] {
        [suppressed, notEnoughData, cycleDayPrefix, nextWindowLabel, basisNote, windowWithheld]
            + Confidence.allCases.map(confidenceWord)
    }
}

struct CycleSummaryView: View {
    /// Observe the underlying records DIRECTLY so SwiftUI establishes a dependency: the summary then
    /// recomputes automatically after any log / edit / delete OR a suppressed-mode flip (D-06). The
    /// derivation below reads these `@Query` results (not a fresh Repository) so the dependency is
    /// actually registered during `body` evaluation.
    @Query private var bleedingEvents: [CurrentSchema.BleedingEvent]
    @Query private var treatmentStates: [CurrentSchema.TreatmentState]

    private var summary: CycleSummary {
        // Distinct calendar days (by day key, issue #36) that carry a flow-bearing bleeding event.
        let keys = Set(
            bleedingEvents
                .filter { FlowIntensity(raw: $0.flowRaw) != nil }
                .map(\.resolvedDayKey)
        )
        // The latest treatment state decides whether there is a cycle to show NOW (CYCL-03). Bleeding
        // logged during an earlier no-cycle period does not feed the estimate (issue #28).
        let periods = NoCyclePeriod.periods(from: treatmentStates)
        let days = NoCyclePeriod.daysForCycleEstimate(Array(keys), periods: periods)
            .compactMap { DayKey.date(for: $0) }
        return CycleMath.summarize(
            bleedingDays: days, isSuppressed: NoCyclePeriod.isActive(treatmentStates), today: .now)
    }

    var body: some View {
        // The container carries the `home.cycleSummary` slot id; children keep their own ids
        // (`.suppressed` / `.notEnoughData` / `.derived`) so the E2E can assert each state distinctly.
        VStack(alignment: .leading, spacing: 4) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.cycleSummary")
    }

    @ViewBuilder
    private var content: some View {
        let summary = self.summary
        if summary.isSuppressed {
            // 1. Suppressed: emit NOTHING cycle-related — only the neutral off-state line (D-09).
            Text(CycleSummaryCopy.suppressed)
                .font(.subheadline)
                .foregroundStyle(Self.softText)
                .accessibilityIdentifier("home.cycleSummary.suppressed")
        } else if !summary.hasEnoughData {
            // 2. Sparse: honest "not enough data yet" — never a fabricated value (CYCL-04).
            Text(CycleSummaryCopy.notEnoughData)
                .font(.subheadline)
                .foregroundStyle(Self.softText)
                .accessibilityIdentifier("home.cycleSummary.notEnoughData")
        } else {
            // 3. Derived: cycle-day + a next-period RANGE + a confidence word (D-08/D-10).
            // A container of its own: an identifier on a plain stack is handed down to its children
            // and replaces theirs (`.cycleDay`, `.nextWindow`, `.windowWithheld`, `.confidence`).
            derivedSummary(summary)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("home.cycleSummary.derived")
        }
    }

    /// Light "primary" text — the summary renders ON the rose→plum gradient card on Home.
    private static let primaryText = Color.white
    /// Light "secondary" text for the same gradient context.
    private static let softText = Color.white.opacity(0.82)

    private func derivedSummary(_ summary: CycleSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let cycleDay = summary.cycleDay {
                Text("\(CycleSummaryCopy.cycleDayPrefix) \(cycleDay)")
                    .bloomFont(size: 22, weight: .semibold, design: .serif, relativeTo: .title2)
                    .foregroundStyle(Self.primaryText)
                    .accessibilityIdentifier("home.cycleSummary.cycleDay")
            }
            if let range = summary.nextPeriod {
                // A DATE RANGE — never a single hard date (D-08).
                Text("\(CycleSummaryCopy.nextWindowLabel): \(formattedRange(range))")
                    .font(.subheadline)
                    .foregroundStyle(Self.softText)
                    .accessibilityIdentifier("home.cycleSummary.nextWindow")
            } else if summary.estimateWithheld {
                // Too irregular for a useful range: say so instead of a window of several weeks (#44).
                Text(CycleSummaryCopy.windowWithheld)
                    .font(.subheadline)
                    .foregroundStyle(Self.softText)
                    .accessibilityIdentifier("home.cycleSummary.windowWithheld")
            }
            Text("\(CycleSummaryCopy.confidenceWord(summary.confidence)) \u{00B7} \(CycleSummaryCopy.basisNote)")
                .font(.caption)
                .foregroundStyle(Self.softText)
                .accessibilityIdentifier("home.cycleSummary.confidence")
        }
    }

    /// Format a next-period estimate as a date RANGE (e.g. "Jun 5 – Jun 9"), never a single date.
    private func formattedRange(_ range: ClosedRange<Date>) -> String {
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(range.lowerBound.formatted(style)) \u{2013} \(range.upperBound.formatted(style))"
    }
}
