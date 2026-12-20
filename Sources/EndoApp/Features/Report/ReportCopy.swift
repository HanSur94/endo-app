// Requirement: RPRT-01 / RPRT-02 (Phase 10, D-05) — the auditable fixed-copy choke-point for the report.
//
// Clones the `CycleSummaryCopy` / `InsightsCopy` posture: an `enum` of fixed static strings + an
// `auditableStrings` array `CopyAuditTests` scans against `ClaimsPolicy.forbiddenVerbs` /
// `forbiddenGenderedTokens` AND a numeric-confidence scan. Centralizing EVERY fixed report string here
// (Surface 1 on-screen builder/preview AND Surface 2 PDF) is what makes a causal/diagnostic/gendered
// string FAIL THE BUILD before it can reach a clinician-facing PDF (the T-10-03 mitigation).
//
// The not-medical-advice framing is NOT duplicated here — Plan 02's renderer reuses `Disclaimer.text`
// (the single source of truth) verbatim, never a retyped copy.
//
// SUBSTRING DISCIPLINE (mirrors InsightsCopy's notes): the audit is a SUBSTRING scan that cannot tell
// the gendered "her" from innocuous "t-her-e"/"ot-her", and flags the forbidden verb "will". Wording is
// chosen so it passes the audit — the audit WINS over the UI-SPEC draft phrasing (UI-SPEC §Copywriting
// Contract explicitly defers final wording to this enum). Reworded vs. the UI-SPEC draft:
//   • empty-state body avoids "there's"/"here's"/"will fill" → "Log a few days in this range, then your
//     report fills in." ("report" / "your" carry no forbidden substring).
//   • legend avoids "other"/"there" ("ot-her"/"t-her-e" trip the "her" scan).
import Foundation

/// The fixed (non-data) copy the report surfaces can render — one auditable surface (mirrors
/// `InsightsCopy`). NO medical-purpose/causal verb, NO gendered token, NO numeric confidence.
enum ReportCopy {

    // MARK: Surface 1 — Settings entry + builder/preview (UI-SPEC §Copywriting Contract)

    static let settingsEntryLabel = String(localized: "Export report")
    static let settingsEntryFooter =
        String(localized: "Create a PDF summary of a date range to share with your clinician. It is made on your device and only leaves it if you choose to share it.")

    static let builderTitle = String(localized: "Export report")
    static let generateCTA = String(localized: "Generate PDF")

    static let presetLast30 = String(localized: "Last 30 days")
    static let presetLast90 = String(localized: "Last 90 days")
    static let presetCustom = String(localized: "Custom range")

    static let rangeFromLabel = String(localized: "From")
    static let rangeToLabel = String(localized: "To")

    static let shareAction = String(localized: "Share")

    /// The paper-size switch in the builder (issue #48).
    static let pageSizeLabel = String(localized: "Paper size")
    static let pageSizeA4 = String(localized: "A4")
    static let pageSizeLetter = String(localized: "US Letter")
    static let pageSizeFooter =
        String(localized: "Set from your region. Change it if your printer uses a different size.")

    static let emptyHeading = String(localized: "Nothing to report yet")
    /// Reworded from the UI-SPEC draft to pass the substring audit (no "there's"/"here's"/"will fill").
    static let emptyBody =
        String(localized: "Log a few days in this range, then your report fills in. Try a wider range, or log a day first.")

    static let generatingCaption = String(localized: "Generating your report…")

    static let errorHeading = String(localized: "We couldn't build the report")
    static let errorBody = String(localized: "Something went wrong creating the PDF. Please try again.")
    static let errorRetry = String(localized: "Try again")

    /// Invalid-range guard (drives the Generate-disabled state in Plan 03 when "To" precedes "From").
    static let invalidRange = String(localized: "Pick an end date on or after the start date.")

    // MARK: Surface 2 — PDF document copy (UI-SPEC §Copywriting Contract / §Honesty Contract)

    static let pdfTitle = String(localized: "OpenEndo — Self-Tracking Report")

    // The 8 numbered section headings (D-04 order). Plain, descriptive nouns — no causal/diagnostic verb.
    static let sectionHeaderTitle = String(localized: "1. Overview")
    static let sectionSummaryTitle = String(localized: "2. Coverage")
    static let sectionSymptomsTitle = String(localized: "3. Symptoms & pain")
    static let sectionCycleTitle = String(localized: "4. Cycle & bleeding")
    static let sectionLifestyleTitle = String(localized: "5. Daily factors")
    static let sectionInsightsTitle = String(localized: "6. Patterns")
    static let sectionLegendTitle = String(localized: "7. Source labels")

    // Summary / coverage line scaffolding (the day count is interpolated; this is the fixed wording).
    static func coverageLine(daysLogged: Int) -> String {
        String(localized: "Logged days in this range: \(daysLogged)")
    }

    // Symptoms table column headers (descriptive, absolute — never cycle-relative).
    static let symptomsColSymptom = String(localized: "Symptom")
    static let symptomsColRange = String(localized: "Severity range")
    static let symptomsColDays = String(localized: "report.daysLogged", defaultValue: "Days logged")
    /// One symptom row's severity-range cell (e.g. "2–6"); a dash when no severity was recorded.
    static func severityRange(min: Int?, max: Int?) -> String {
        guard let min, let max else { return "\u{2014}" }   // em dash = no severity recorded
        return min == max ? "\(min)" : "\(min)\u{2013}\(max)"
    }

    // Lifestyle / daily-factor row labels (absence ≠ 0; a nil field renders `notLogged`).
    static let lifestyleSleep = String(localized: "Sleep")
    static let lifestyleActivity = String(localized: "Activity")
    static let lifestyleFood = String(localized: "Food logged")
    static let lifestyleStress = String(localized: "Stress")
    static let lifestyleMood = String(localized: "Mood")
    /// The honest absence marker for an unlogged factor (absence ≠ 0 — distinct from a logged value).
    static let notLogged = String(localized: "Not logged")
    static let foodYes = String(localized: "Yes")

    // Cycle section derived framing. `cycleDayValue` formats the optional cycle-day; the next-window is a
    // DATE RANGE the renderer interpolates around `cycleNextWindowLabel`.
    static func cycleDayValue(_ day: Int) -> String { String(localized: "Cycle day \(day)") }
    /// A plain confidence WORD for a derived cycle estimate (never a number/percentage — D-11).
    static func cycleConfidenceWord(_ confidence: Confidence) -> String {
        switch confidence {
        case .high:   return String(localized: "Confidence: high")
        case .medium: return String(localized: "Confidence: medium")
        case .low:    return String(localized: "Confidence: low")
        case .none:   return String(localized: "Confidence: low")
        }
    }
    /// The header-meta format: "Generated {date} · Covers {start} – {end}" (a date RANGE, never a single
    /// hard date). The dates are interpolated by the renderer; this is the fixed scaffolding.
    static func headerMeta(generated: String, rangeStart: String, rangeEnd: String) -> String {
        String(localized: "Generated \(generated) \u{00B7} Covers \(rangeStart) \u{2013} \(rangeEnd)")
    }

    // Source tags (glyph + word, never color — RPRT-02). Map a SectionSource to its word.
    static let sourceSelfReported = String(localized: "Self-reported")
    static let sourceAppleHealth = String(localized: "From Apple Health")
    static let sourceMixed = String(localized: "Mixed")

    /// The PDF word for an aggregated `SectionSource` (`.none` → empty: no badge, SC3 honesty).
    static func sourceTag(_ source: SectionSource) -> String {
        switch source {
        case .selfReported: return sourceSelfReported
        case .appleHealth:  return sourceAppleHealth
        case .mixed:        return sourceMixed
        case .none:         return ""
        }
    }

    // Source legend (section 7). Reworded to avoid the "her" substring in "other"/"there".
    static let legendIntro = String(localized: "Source labels:")
    static let legendSelfReported = String(localized: "Self-reported — you logged this in OpenEndo.")
    static let legendAppleHealth = String(localized: "From Apple Health — imported read-only from Apple Health.")
    static let legendMixed = String(localized: "Mixed — both sources contributed to this period.")

    /// The honest per-section sparse line (mirrors `CycleSummaryCopy.notEnoughData`; absence ≠ 0).
    static let notEnoughDataInRange = String(localized: "Not enough data in this range.")

    // Cycle section (mirrors CycleSummaryCopy — the no-phantom-cycle off-state + derived framing).
    static let cycleSuppressed = String(localized: "Cycle tracking is off.")
    static let cycleDayPrefix = String(localized: "Cycle day")
    static let cycleNextWindowLabel = String(localized: "Estimated next window")

    /// The insights-section sparse line (the engine surfaces nothing fabricated for a sparse range).
    static let insightsSparse = String(localized: "Not enough data to show insights for this range.")

    /// The page footer framing, repeated on every page so it survives a single detached printed page.
    static let footer = String(localized: "Self-tracked, not diagnostic \u{00B7} OpenEndo")
    /// The page-number format (e.g. "Page 2 of 5"); digits are interpolated by the renderer.
    static func pageNumber(_ n: Int, of total: Int) -> String { String(localized: "Page \(n) of \(total)") }

    // MARK: - Auditable surface

    /// Every fixed string the report surfaces can show — the array `CopyAuditTests` scans. (The
    /// disclaimer prose is NOT here; Plan 02 reuses `Disclaimer.text` verbatim and it is audited by
    /// `DisclaimerTests`.)
    static var auditableStrings: [String] {
        [
            // Surface 1
            settingsEntryLabel, settingsEntryFooter, builderTitle, generateCTA,
            presetLast30, presetLast90, presetCustom,
            rangeFromLabel, rangeToLabel, shareAction,
            pageSizeLabel, pageSizeA4, pageSizeLetter, pageSizeFooter,
            emptyHeading, emptyBody, generatingCaption,
            errorHeading, errorBody, errorRetry, invalidRange,
            // Surface 2
            pdfTitle,
            headerMeta(generated: "Jun 9, 2026", rangeStart: "May 10", rangeEnd: "Jun 9"),
            sectionHeaderTitle, sectionSummaryTitle, sectionSymptomsTitle, sectionCycleTitle,
            sectionLifestyleTitle, sectionInsightsTitle, sectionLegendTitle,
            coverageLine(daysLogged: 12),
            symptomsColSymptom, symptomsColRange, symptomsColDays, severityRange(min: 2, max: 6),
            lifestyleSleep, lifestyleActivity, lifestyleFood, lifestyleStress, lifestyleMood,
            notLogged, foodYes,
            cycleDayValue(7),
            sourceSelfReported, sourceAppleHealth, sourceMixed,
            legendIntro, legendSelfReported, legendAppleHealth, legendMixed,
            notEnoughDataInRange,
            cycleSuppressed, cycleDayPrefix, cycleNextWindowLabel,
            insightsSparse,
            footer, pageNumber(2, of: 5),
        ]
        + Confidence.allCases.map(cycleConfidenceWord)
    }
}
