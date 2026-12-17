// Requirement: INST-01..04 / D-11 / T-08-09 — the auditable chrome-copy surface for the dashboard.
//
// Clones the `CycleSummaryCopy` posture: an `enum` of fixed static strings + an `auditableStrings`
// array that `CopyAuditTests` scans against `ClaimsPolicy.forbiddenVerbs` / `forbiddenGenderedTokens`
// AND a numeric-confidence scan (no "%", "p =", "r =", or bare digit-as-confidence — D-11).
//
// ALL strings here are the CHROME the UI adds around the engine's already-gated `headline`/`detail`
// (Phase 6 `ForbiddenTerms`). The not-medical-advice framing is NOT duplicated here — it is reused
// verbatim via `Disclaimer.text` / `DisclaimerBanner`.
//
// HONESTY NOTES baked into the wording:
//   • Confidence is one of THREE plain-language words only — never a number/percentage (D-11).
//   • Direction uses "trending up/down/steady" — deliberately NOT "higher"/"lower", which contain the
//     gendered substring "her" (ClaimsPolicy.forbiddenGenderedTokens).
//   • The Correlations section reads "Possible associations" (avoids "Correlations" implying causation;
//     matches ClaimsPolicy.allowedFraming "possible association").
import Foundation
import EndoInsights

/// The fixed (non-engine) copy the Insights dashboard chrome can render. Centralized as one auditable
/// surface scanned by `CopyAuditTests` (mirrors `CycleSummaryCopy`).
enum InsightsCopy {

    // MARK: Confidence (plain-language ONLY — D-11, never a number)

    static let confidenceLow = String(localized: "Low — possible association")
    static let confidenceMedium = String(localized: "Medium — possible association")
    static let confidenceHigh = String(localized: "High — possible association")

    /// Map an engine `InsightConfidence` to its plain-language pill word. `.none` collapses to the low
    /// wording (the gate never surfaces a `.none`-confidence card, but the mapping stays total).
    static func confidenceWord(_ confidence: InsightConfidence) -> String {
        switch confidence {
        case .high:   return confidenceHigh
        case .medium: return confidenceMedium
        case .low:    return confidenceLow
        case .none:   return confidenceLow
        }
    }

    // MARK: Confidence explainer (the ⓘ popover on the pill — in-app transparency for the levels)

    // NB: curated against the SUBSTRING audits — no "her" host words (other/clearer/whether…), no
    // "causes"/"will"/"treat…", no %/p=/r= tokens. Deliberately QUALITATIVE (no threshold numbers),
    // so the copy can never drift from the engine's gate constants.
    static let confidenceInfoTitle = String(localized: "What does this label mean?")
    static let confidenceInfoBody = String(localized: "Low, Medium, and High describe how much of your own logged data supports a pattern. More logged days — and, for possible associations, a bigger difference between days — move a label from Low toward High. When your data is too sparse, a pattern is not shown at all. The label is descriptive only: it points to a possible association in your logs. It is not proof of a cause, and it is not medical advice.")

    // MARK: Section headers (UI-SPEC Component Inventory A / Copywriting Contract)

    static let sectionTrends = String(localized: "Trends")
    static let sectionCyclePhase = String(localized: "Cycle phase")
    static let sectionCorrelations = String(localized: "Possible associations")

    // MARK: Screen order (issue #45)

    static let highlightsTitle = String(localized: "Strongest patterns")
    static let newBadge = String(localized: "New")
    static let showFewer = String(localized: "Show fewer")
    static func showAll(_ count: Int) -> String { String(localized: "Show all \(count)") }
    static let disclaimerShort = String(localized: "Not medical advice")
    static let disclaimerReadFull = String(localized: "Read the full note")
    /// The one progress line that replaces a separate "not enough data yet" card per pattern.
    static func pendingPatterns(_ count: Int) -> String {
        count == 1
            ? String(localized: "1 pattern needs more logged days.")
            : String(localized: "\(count) patterns need more logged days.")
    }

    // MARK: Empty / sparse honest states (D-07)

    // NB: the UI-SPEC wording is adjusted so it passes the ClaimsPolicy SUBSTRING audit, which cannot
    // distinguish the gendered "her" from innocuous substrings like "t-her-e" / "her-e", and flags the
    // forbidden verb "will". Meaning is preserved; the audit is the honesty choke-point that wins.
    static let emptyHeading = String(localized: "Keep logging — insights appear once you have enough data.")
    static let emptyBody = String(localized: "As you log your symptoms and daily factors, the app looks for patterns in your own data and shows them on this screen. Nothing to see yet — keep going.")
    static let sparseTitle = String(localized: "Not enough data yet.")
    static let sparseSubtitle = String(localized: "Keep logging and this fills in over time.")

    // MARK: Supporting evidence + window labels (words only — never a coefficient/percentage)

    /// Plain-words evidence line built from `sampleSize` (e.g. "Seen across 12 logged days.").
    static func supportingEvidence(loggedDays: Int) -> String {
        String(localized: "Seen across \(loggedDays) logged days.")
    }

    /// Map a `TrendWindow` to its plain-language label.
    static func windowLabel(_ window: TrendWindow) -> String {
        switch window {
        case .last7:   return String(localized: "last 7 days")
        case .last30:  return String(localized: "last 30 days")
        case .last90:  return String(localized: "last 90 days")
        case .allTime: return String(localized: "all time")
        }
    }

    static let basisNote = String(localized: "Based on your logs.")

    // MARK: Direction words (descriptive — NEVER "higher"/"lower" → the "her" trap)

    static let directionUp = String(localized: "trending up")
    static let directionDown = String(localized: "trending down")
    static let directionSteady = String(localized: "steady")

    // MARK: Dismiss affordance (a preference, not destruction)

    static let dismissAction = String(localized: "This isn't right")
    static let dismissConfirmation = String(localized: "Thanks — we won't show that again.")

    // MARK: Load/recompute states

    static let loadError = String(localized: "We couldn't update your insights just now. Your logs are safe — pull to refresh or try again in a moment.")
    static let updating = String(localized: "Updating…")

    /// A one-line chart text summary so a chart is NEVER the sole carrier of meaning (chart a11y).
    /// e.g. "Pelvic pain severity, last 30 days — trending up."
    static func chartSummary(headline: String, window: TrendWindow, direction: String) -> String {
        let windowText = windowLabel(window)
        return String(localized: "\(headline), \(windowText) — \(direction).")
    }

    // MARK: Chart-scrub tooltip (Phase 13, CHART-02 — LOCKED wording, UI-SPEC Copywriting Contract)

    /// The gap-day tooltip line — the explicit honest absence (CONTEXT "Gap-Ehrlichkeit"):
    /// never "0", never "No data", never an error tone. The gap is information, not an error.
    static let scrubNotLogged = String(localized: "Not logged")

    /// The logged-day tooltip value line (e.g. "Severity 6 of 10") — the SINGLE source of truth for
    /// the per-mark accessibilityValue vocabulary too (IN-02: the per-mark values now route through
    /// this function, so the casing is genuinely consistent). A literal severity-0 day reads
    /// "Severity 0 of 10" — textually distinct from `scrubNotLogged` (absence ≠ 0).
    /// NB: digits in a factual readout are legal — the bare-digit audit scan is scoped to the
    /// three confidence words (D-11); "Severity" hosts no forbidden substring.
    static func scrubSeverity(_ value: Int) -> String {
        String(localized: "Severity \(value) of 10")
    }

    /// Every fixed string this surface can show — the array `CopyAuditTests` scans. (Engine
    /// headline/detail are NOT here; they are gate-audited in Phase 6 and rendered verbatim.)
    static var auditableStrings: [String] {
        var strings: [String] = [
            confidenceLow, confidenceMedium, confidenceHigh,
            confidenceInfoTitle, confidenceInfoBody,
            sectionTrends, sectionCyclePhase, sectionCorrelations,
            emptyHeading, emptyBody, sparseTitle, sparseSubtitle,
            basisNote,
            directionUp, directionDown, directionSteady,
            dismissAction, dismissConfirmation,
            loadError, updating,
            scrubNotLogged,
            highlightsTitle, newBadge, showFewer, showAll(12),
            disclaimerShort, disclaimerReadFull,
            pendingPatterns(1), pendingPatterns(4),
        ]
        strings += InsightConfidence.allCases.map(confidenceWord)
        strings += TrendWindow.allCases.map(windowLabel)
        // A representative supporting-evidence line (the static prefix/suffix is what we audit).
        strings.append(supportingEvidence(loggedDays: 12))
        // A representative scrub-tooltip value line (the static prefix/suffix is what we audit;
        // registered in the SAME change that introduces the string — RESEARCH Pitfall 5).
        strings.append(scrubSeverity(6))
        return strings
    }
}
