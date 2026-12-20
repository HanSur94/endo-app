// The registered Insights-dashboard CHROME copy — a new `AuditableCopy` source in `:app`, appended to
// [CopyAuditRegistry.sources] in the SAME change (the LOAD-BEARING RULE, CLAUDE.md / MEMORY
// `endo-copy-audit-substring-gate`), so `CopyAuditTest` scans it from birth (22-UI-SPEC §Copywriting).
//
// SCOPE: this owns ONLY the app-chrome strings the Phase-22 dashboard renders AROUND the insights —
// section headers, the plain-language confidence words, the honest empty/sparse states, the dismiss
// affordance, the window labels, and the words-only evidence line. The insight COPY ITSELF (headline /
// detail / the calm flare + recommendation templates) is engine-generated and ALREADY audited in
// `:insights` (rendered VERBATIM); it is NOT re-registered here.
//
// SUBSTRING-GATE NOTE (Pitfall 2 — the CopyAudit scan is a case-insensitive SUBSTRING match against
// `ClaimsPolicy`, which reuses the drift-guarded `:insights` `ForbiddenTerms`): every string below is
// hand-curated to dodge the forbidden substrings entirely, including the innocent host-word traps —
//   • Direction words use `trending up` / `trending down`, NEVER `higher` / `lower` (⊃ the gendered `her`).
//   • The not-medical-advice framing is NOT duplicated here — it is reused via the exempt
//     [Disclaimer.text] / `DisclaimerBanner`, so this file never restates "diagnose/treat/cure/prevent".
//   • No load-error string is ported: [com.endoapp.app.insights.InsightsUiState] has no error channel
//     (the coordinator swallows a persist failure best-effort), so there is no error surface to render —
//     and the UI-SPEC's load-error copy ("…try again…") would trip the imperative `try` substring anyway.
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.insights.InsightConfidence
import com.endoapp.insights.TrendWindow

/**
 * The fixed dashboard-chrome strings the Insights tab renders. Exposed as named members so each render
 * site references a single source, and collected in [auditableStrings] for the `CopyAudit` substring scan.
 */
object InsightsCopy : AuditableCopy {

    /** The presentational subtitle under the "Insights" title (block 1). */
    /** The screen title. */
    val TITLE: String get() = str(R.string.insights_title)

    val SUBTITLE: String get() = str(R.string.insights_subtitle)

    // --- The five fixed-order kind-section headers (22-UI-SPEC §A block order) ---

    /** Section 5 — placed FIRST by POSITION only (calm-flare; the ONLY sanctioned "warning" word). */
    val SECTION_FLARE: String get() = str(R.string.insights_section_flare)
    val SECTION_TRENDS: String get() = str(R.string.insights_section_trends)
    val SECTION_CYCLE_PHASE: String get() = str(R.string.insights_section_cycle_phase)

    /** "Possible associations" — deliberately avoids "Correlations"/causation framing. */
    val SECTION_ASSOCIATIONS: String get() = str(R.string.insights_section_associations)
    val SECTION_RECOMMENDATIONS: String get() = str(R.string.insights_section_recommendations)

    // --- Plain-language confidence words (H6 — text, NEVER a number, NEVER color alone) ---

    val CONFIDENCE_LOW: String get() = str(R.string.insights_confidence_low)
    val CONFIDENCE_MEDIUM: String get() = str(R.string.insights_confidence_medium)
    val CONFIDENCE_HIGH: String get() = str(R.string.insights_confidence_high)

    /** The qualitative confidence explainer (⊂ the info popover) — no threshold numbers, no percent. */
    val CONFIDENCE_INFO_TITLE: String get() = str(R.string.insights_confidence_info_title)
    val CONFIDENCE_INFO_BODY: String get() = str(R.string.insights_confidence_info_body)

    /** The per-card basis note (block 5 of the card anatomy). */
    val BASIS_NOTE: String get() = str(R.string.insights_basis_note)

    // --- Window labels (the trend/evidence supporting line) ---

    val WINDOW_LAST7: String get() = str(R.string.insights_window_last7)
    val WINDOW_LAST30: String get() = str(R.string.insights_window_last30)
    val WINDOW_LAST90: String get() = str(R.string.insights_window_last90)
    val WINDOW_ALL_TIME: String get() = str(R.string.insights_window_all_time)

    // --- Direction words (NEVER higher/lower — the "her" substring trap) ---

    val DIRECTION_UP: String get() = str(R.string.insights_direction_up)
    val DIRECTION_DOWN: String get() = str(R.string.insights_direction_down)
    val DIRECTION_STEADY: String get() = str(R.string.insights_direction_steady)

    // --- Non-destructive dismiss (gray/secondary — NEVER red; §Interaction) ---

    val DISMISS_ACTION: String get() = str(R.string.insights_dismiss_action)
    val DISMISS_CONFIRMATION: String get() = str(R.string.insights_dismiss_confirmation)

    /** The subtle non-blocking recompute caption (block 4). */
    val UPDATING: String get() = str(R.string.insights_updating)

    // --- The two honest non-enough states (§A states table) ---

    val EMPTY_HEADING: String get() = str(R.string.insights_empty_heading)
    val EMPTY_BODY: String get() = str(R.string.insights_empty_body)

    val SPARSE_TITLE: String get() = str(R.string.insights_sparse_title)
    val SPARSE_SUBTITLE: String get() = str(R.string.insights_sparse_subtitle)

    // --- At-a-glance stat-strip tile labels (block 2) ---

    val STAT_TOTAL_LABEL: String get() = str(R.string.insights_stat_total_label)
    val STAT_KINDS_LABEL: String get() = str(R.string.insights_stat_kinds_label)

    /** The plain-language confidence word for a level (LOW and NONE share the "Low" label). */
    fun confidenceWord(confidence: InsightConfidence): String = when (confidence) {
        InsightConfidence.HIGH -> CONFIDENCE_HIGH
        InsightConfidence.MEDIUM -> CONFIDENCE_MEDIUM
        InsightConfidence.LOW, InsightConfidence.NONE -> CONFIDENCE_LOW
    }

    /** The absolute-window label for an insight's [TrendWindow]. */
    fun windowLabel(window: TrendWindow): String = when (window) {
        TrendWindow.LAST7 -> WINDOW_LAST7
        TrendWindow.LAST30 -> WINDOW_LAST30
        TrendWindow.LAST90 -> WINDOW_LAST90
        TrendWindow.ALL_TIME -> WINDOW_ALL_TIME
    }

    /** The words-only evidence line — a factual tally (a bare digit is legal; NEVER a coefficient/%). */
    fun seenAcross(loggedDays: Int): String = str(R.string.insights_seen_across, loggedDays)

    override val auditableStrings: List<String> get() = listOf(
        TITLE,
        SUBTITLE,
        SECTION_FLARE, SECTION_TRENDS, SECTION_CYCLE_PHASE, SECTION_ASSOCIATIONS, SECTION_RECOMMENDATIONS,
        CONFIDENCE_LOW, CONFIDENCE_MEDIUM, CONFIDENCE_HIGH,
        CONFIDENCE_INFO_TITLE, CONFIDENCE_INFO_BODY,
        BASIS_NOTE,
        WINDOW_LAST7, WINDOW_LAST30, WINDOW_LAST90, WINDOW_ALL_TIME,
        DIRECTION_UP, DIRECTION_DOWN, DIRECTION_STEADY,
        DISMISS_ACTION, DISMISS_CONFIRMATION,
        UPDATING,
        EMPTY_HEADING, EMPTY_BODY,
        SPARSE_TITLE, SPARSE_SUBTITLE,
        STAT_TOTAL_LABEL, STAT_KINDS_LABEL,
        // A representative words-only evidence line (the static prefix/suffix is what we audit).
        seenAcross(3),
    )
}
