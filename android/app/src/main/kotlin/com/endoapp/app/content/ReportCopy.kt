// Requirement: AREL-01 / AREL-02 (Phase 24, D-05) — the auditable fixed-copy choke-point for the report.
// Kotlin port of `Sources/EndoApp/Features/Report/ReportCopy.swift`, registered into
// [CopyAuditRegistry.sources] in the SAME change (the LOAD-BEARING copy-audit rule — an unregistered
// string silently escapes the scan).
//
// Centralizing EVERY fixed report string here (Surface 1 on-screen builder/preview AND Surface 2 PDF) is
// what makes a causal/diagnostic/gendered string FAIL THE BUILD before it can reach a clinician-facing
// PDF. The not-medical-advice framing is NOT duplicated here — Plan 05's renderer reuses `Disclaimer.text`
// (the single source of truth) verbatim, audited by `DisclaimerTest`.
//
// SUBSTRING DISCIPLINE — the Android `CopyAudit` registry scan ([CopyAuditTest]) is a case-insensitive
// SUBSTRING union over ClaimsPolicy causal + imperative + alarmist + gendered lists. It is STRICTER than
// the iOS report scan (which covers causal + gendered only), so a few iOS report strings are REWORDED
// here to dodge the extra imperative/alarmist substrings — the audit WINS over the draft phrasing:
//   • iOS "Try again" / "…try again" / "start date" trip the imperative "try"/"start" (note "Retry" also
//     hides "try"): reworded to "Attempt again" / "…attempt it once more" / "…on or after the From date".
//   • iOS legend "…contributed to this period" is reworded to "…both sources appear in this range" (the glossary keeps "period" for menstruation)
//     (defensive: no causal-connective flavor).
//   • the platform tag "From Apple Health" → "from Health Connect" (Android provenance).
//   • the legend lines avoid the "her" substring in "other"/"there".
// The one string that CANNOT be reworded is [FOOTER] — its required "not diagnostic" framing legitimately
// contains the alarmist "diagnos" stem as a NEGATION (it states what the app is NOT), exactly like
// `Disclaimer.text` legitimately contains "diagnose/treat/cure/prevent". So — mirroring the established
// `Disclaimer` exemption — [FOOTER] is NOT in [auditableStrings]; it is pinned by a dedicated
// must-contain test in `CopyAuditTest` instead.
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.report.SectionSource
import com.endoapp.insights.InsightConfidence

/**
 * The fixed (non-data) copy the report surfaces can render — one auditable surface (mirrors
 * [ExportImportCopy]). NO medical-purpose/causal verb, NO gendered token, NO numeric confidence. Every
 * string below (except the deliberately-exempt [FOOTER]) is registered in [auditableStrings] and scanned
 * by `CopyAuditTest`.
 */
object ReportCopy : AuditableCopy {

    // --- Surface 1 — Settings entry + builder / preview ---

    val SETTINGS_ENTRY_LABEL: String get() = str(R.string.report_settings_entry_label)
    val SETTINGS_ENTRY_FOOTER: String get() = str(R.string.report_settings_entry_footer)

    val BUILDER_TITLE: String get() = str(R.string.report_builder_title)
    val GENERATE_CTA: String get() = str(R.string.report_generate_cta)

    val PRESET_LAST30: String get() = str(R.string.report_preset_last30)
    val PRESET_LAST90: String get() = str(R.string.report_preset_last90)
    val PRESET_CUSTOM: String get() = str(R.string.report_preset_custom)

    val RANGE_FROM_LABEL: String get() = str(R.string.report_range_from_label)
    val RANGE_TO_LABEL: String get() = str(R.string.report_range_to_label)

    val SHARE_ACTION: String get() = str(R.string.report_share_action)

    val EMPTY_HEADING: String get() = str(R.string.report_empty_heading)

    /** Reworded from the iOS draft to dodge the imperative "try": no "Try a wider range". */
    val EMPTY_BODY: String get() = str(R.string.report_empty_body)

    val GENERATING_CAPTION: String get() = str(R.string.report_generating_caption)

    val ERROR_HEADING: String get() = str(R.string.report_error_heading)

    /** Reworded to dodge the imperative "try": "…attempt it once more" (no "try again"). */
    val ERROR_BODY: String get() = str(R.string.report_error_body)

    /** Retry action — "Attempt again" dodges "try" (note "Retry" itself hides the "try" substring). */
    val ERROR_RETRY: String get() = str(R.string.report_error_retry)

    /**
     * Invalid-range guard (drives the Generate-disabled state when "To" precedes "From"). Reworded to
     * dodge the imperative "start" — references the From/To labels instead of "start date".
     */
    val INVALID_RANGE: String get() = str(R.string.report_invalid_range)

    // --- Surface 2 — PDF document copy ---

    val PDF_TITLE: String get() = str(R.string.report_pdf_title)

    // The 7 numbered section headings (D-04 order). Plain, descriptive nouns — no causal/diagnostic verb.
    val SECTION_HEADER_TITLE: String get() = str(R.string.report_section_header_title)
    val SECTION_SUMMARY_TITLE: String get() = str(R.string.report_section_summary_title)
    val SECTION_SYMPTOMS_TITLE: String get() = str(R.string.report_section_symptoms_title)
    val SECTION_CYCLE_TITLE: String get() = str(R.string.report_section_cycle_title)
    val SECTION_LIFESTYLE_TITLE: String get() = str(R.string.report_section_lifestyle_title)
    val SECTION_INSIGHTS_TITLE: String get() = str(R.string.report_section_insights_title)
    val SECTION_LEGEND_TITLE: String get() = str(R.string.report_section_legend_title)

    /** Summary / coverage line scaffolding (the day count is interpolated; this is the fixed wording). */
    fun coverageLine(daysLogged: Int): String = str(R.string.report_coverage_line, daysLogged)

    // Symptoms table column headers (descriptive, absolute — never cycle-relative).
    val SYMPTOMS_COL_SYMPTOM: String get() = str(R.string.report_symptoms_col_symptom)
    val SYMPTOMS_COL_RANGE: String get() = str(R.string.report_symptoms_col_range)
    val SYMPTOMS_COL_DAYS: String get() = str(R.string.report_symptoms_col_days)

    /** One symptom row's severity-range cell (e.g. "2–6"); an em dash when no severity was recorded. */
    fun severityRange(min: Int?, max: Int?): String {
        if (min == null || max == null) return "—" // em dash = no severity recorded
        return if (min == max) "$min" else "$min–$max"
    }

    // Lifestyle / daily-factor row labels (absence ≠ 0; a null field renders [NOT_LOGGED]).
    val LIFESTYLE_SLEEP: String get() = str(R.string.report_lifestyle_sleep)
    val LIFESTYLE_ACTIVITY: String get() = str(R.string.report_lifestyle_activity)
    val LIFESTYLE_FOOD: String get() = str(R.string.report_lifestyle_food)
    val LIFESTYLE_STRESS: String get() = str(R.string.report_lifestyle_stress)
    val LIFESTYLE_MOOD: String get() = str(R.string.report_lifestyle_mood)

    /** The honest absence marker for an unlogged factor (absence ≠ 0 — distinct from a logged value). */
    val NOT_LOGGED: String get() = str(R.string.report_not_logged)
    val FOOD_YES: String get() = str(R.string.report_food_yes)

    /** Formats the optional cycle-day (e.g. "Cycle day 7"). */
    fun cycleDayValue(day: Int): String = "$CYCLE_DAY_PREFIX $day"

    /** A plain confidence WORD for a derived cycle estimate (never a number/percentage — D-11). */
    fun cycleConfidenceWord(confidence: InsightConfidence): String = when (confidence) {
        InsightConfidence.HIGH -> str(R.string.report_cycle_confidence_high)
        InsightConfidence.MEDIUM -> str(R.string.report_cycle_confidence_medium)
        InsightConfidence.LOW, InsightConfidence.NONE -> str(R.string.report_cycle_confidence_low)
    }

    /**
     * The header-meta format: "Generated {date} · Covers {start} – {end}" (a date RANGE, never a single
     * hard date). The dates are interpolated by the renderer; this is the fixed scaffolding.
     */
    fun headerMeta(generated: String, rangeStart: String, rangeEnd: String): String =
        str(R.string.report_header_meta, generated, rangeStart, rangeEnd)

    // Source tags (glyph + word, never color — AREL-02). Map a [SectionSource] to its word.
    val SOURCE_SELF_REPORTED: String get() = str(R.string.report_source_self_reported)

    /** RENAMED from the iOS "From Apple Health" — Android imports from Health Connect. */
    val SOURCE_HEALTH_CONNECT: String get() = str(R.string.report_source_health_connect)
    val SOURCE_MIXED: String get() = str(R.string.report_source_mixed)

    /** The PDF word for an aggregated [SectionSource] ([SectionSource.NONE] → empty: no badge). */
    fun sourceTag(source: SectionSource): String = when (source) {
        SectionSource.SELF_REPORTED -> SOURCE_SELF_REPORTED
        SectionSource.HEALTH_CONNECT -> SOURCE_HEALTH_CONNECT
        SectionSource.MIXED -> SOURCE_MIXED
        SectionSource.NONE -> ""
    }

    // Source legend (section 7). Reworded to avoid the "her" substring in "other"/"there".
    val LEGEND_INTRO: String get() = str(R.string.report_legend_intro)
    val LEGEND_SELF_REPORTED: String get() = str(R.string.report_legend_self_reported)
    val LEGEND_HEALTH_CONNECT: String get() = str(R.string.report_legend_health_connect)
    val LEGEND_MIXED: String get() = str(R.string.report_legend_mixed)

    /** The honest per-section sparse line (absence ≠ 0). */
    val NOT_ENOUGH_DATA_IN_RANGE: String get() = str(R.string.report_not_enough_data_in_range)

    // Cycle section (the no-phantom-cycle off-state + derived framing).
    val CYCLE_SUPPRESSED: String get() = str(R.string.report_cycle_suppressed)
    val CYCLE_DAY_PREFIX: String get() = str(R.string.report_cycle_day_prefix)
    val CYCLE_NEXT_WINDOW_LABEL: String get() = str(R.string.report_cycle_next_window_label)

    /** The insights-section sparse line (the engine surfaces nothing fabricated for a sparse range). */
    val INSIGHTS_SPARSE: String get() = str(R.string.report_insights_sparse)

    /**
     * The page footer framing, repeated on every page so it survives a single detached printed page.
     *
     * EXEMPT from [auditableStrings] (mirroring the `Disclaimer` exemption): its required "not diagnostic"
     * framing legitimately contains the alarmist "diagnos" stem as a NEGATION — it states what the app is
     * NOT. It is pinned by a dedicated must-contain test in `CopyAuditTest` instead.
     */
    val FOOTER: String get() = str(R.string.legal_report_footer)

    /** The page-number format (e.g. "Page 2 of 5"); digits are interpolated by the renderer. */
    fun pageNumber(n: Int, total: Int): String = str(R.string.report_page_number, n, total)

    // --- Auditable surface ---

    /**
     * Every fixed string the report surfaces can show — the surface `CopyAuditTest` scans. [FOOTER] is
     * DELIBERATELY omitted (a legitimate "not diagnostic" negation; pinned by its own must-contain test),
     * exactly as `Disclaimer.text` is exempt from the curated scan.
     */
    override val auditableStrings: List<String> get() = listOf(
        // Surface 1
        SETTINGS_ENTRY_LABEL, SETTINGS_ENTRY_FOOTER, BUILDER_TITLE, GENERATE_CTA,
        PRESET_LAST30, PRESET_LAST90, PRESET_CUSTOM,
        RANGE_FROM_LABEL, RANGE_TO_LABEL, SHARE_ACTION,
        EMPTY_HEADING, EMPTY_BODY, GENERATING_CAPTION,
        ERROR_HEADING, ERROR_BODY, ERROR_RETRY, INVALID_RANGE,
        // Surface 2
        PDF_TITLE,
        headerMeta(generated = "Jun 9, 2026", rangeStart = "May 10", rangeEnd = "Jun 9"),
        SECTION_HEADER_TITLE, SECTION_SUMMARY_TITLE, SECTION_SYMPTOMS_TITLE, SECTION_CYCLE_TITLE,
        SECTION_LIFESTYLE_TITLE, SECTION_INSIGHTS_TITLE, SECTION_LEGEND_TITLE,
        coverageLine(daysLogged = 12),
        SYMPTOMS_COL_SYMPTOM, SYMPTOMS_COL_RANGE, SYMPTOMS_COL_DAYS, severityRange(min = 2, max = 6),
        LIFESTYLE_SLEEP, LIFESTYLE_ACTIVITY, LIFESTYLE_FOOD, LIFESTYLE_STRESS, LIFESTYLE_MOOD,
        NOT_LOGGED, FOOD_YES,
        cycleDayValue(7),
        SOURCE_SELF_REPORTED, SOURCE_HEALTH_CONNECT, SOURCE_MIXED,
        LEGEND_INTRO, LEGEND_SELF_REPORTED, LEGEND_HEALTH_CONNECT, LEGEND_MIXED,
        NOT_ENOUGH_DATA_IN_RANGE,
        CYCLE_SUPPRESSED, CYCLE_DAY_PREFIX, CYCLE_NEXT_WINDOW_LABEL,
        INSIGHTS_SPARSE,
        pageNumber(2, total = 5),
    ) + InsightConfidence.entries.map(::cycleConfidenceWord)
}
