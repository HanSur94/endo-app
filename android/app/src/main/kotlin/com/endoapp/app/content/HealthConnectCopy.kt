// The registered user-facing copy for the WHOLE Phase-21 Health Connect surface — a new
// `AuditableCopy` source in `:app`, the Kotlin analog of the iOS `HealthConnectCopy.swift`. Per the
// LOAD-BEARING RULE (CLAUDE.md / MEMORY `endo-copy-audit-substring-gate`), every string here is
// registered into [CopyAuditRegistry.sources] in the SAME change that introduces the connect/import
// screens that render it, so `CopyAuditTest` scans it from birth.
//
// SUBSTRING-GATE RE-VERIFICATION (this change): the CopyAudit scan is a case-insensitive SUBSTRING
// match against `ClaimsPolicy` (causal / imperative / alarmist / gendered / precision). EVERY string
// below was re-checked BY HAND against the forbidden lists — in particular the imperative traps
// should/use/start/stop/take/try/cut, the causal traps treat/will/cause, and the "her" gendered
// substring trap (here/there/other/higher/gather/together). Notable near-misses that were curated
// around rather than tripped:
//   - "Continue" is safe — it ends "…nue", NOT the imperative "use".
//   - "history" is safe — it is h-i-s-t-o-r-y, it does NOT contain the gendered "her" (h-e-r).
//   - the empty-state deliberately says "on this screen" (NOT "here", which is clean, but the iOS
//     source avoided it to sidestep the "her" family entirely) and "when an app writes …" (no "use").
//   - "update"/"add"/"keep logging by hand" carry no forbidden substring.
// The automated `CopyAuditTest` is the enforcing artifact; this hand re-check is the belt.
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The single copy surface for the entire Health Connect phase (connect entry point → rationale →
 * import states → provenance → denial → availability-unavailable states). Every string is a named
 * constant so each composable references one source, and all are collected in [auditableStrings] for
 * the `CopyAudit` substring scan. Transcribed VERBATIM from 21-RESEARCH.md §Health Connect UX (which
 * pre-checked each string); re-verified by hand here.
 *
 * FRAMING: informational, on-device, READ-ONLY throughout — never a diagnostic or medical claim, and
 * never gendered. Manual logging is the hero path in every availability-unavailable state.
 */
object HealthConnectCopy : AuditableCopy {

    // --- Entry point (Settings and/or Log) ---

    /** The Bloom row/card label that opens the connect flow. */
    val ENTRY_LABEL: String get() = str(R.string.health_entry_label)

    /** The entry-point caption — what it brings in, read-only, on device. */
    val ENTRY_CAPTION: String get() = str(R.string.health_entry_caption)

    // --- Screen A — rationale-before-permission (HealthRationaleScreen, the manifest rationale target) ---

    /** Rationale headline (same label as the entry point). */
    val RATIONALE_HEADLINE: String get() = str(R.string.health_rationale_headline)

    /** Read-only line — the app only reads, never writes. */
    val RATIONALE_READ_ONLY: String get() = str(R.string.health_rationale_read_only)

    /** Privacy line — data stays on device. */
    val RATIONALE_PRIVATE: String get() = str(R.string.health_rationale_private)

    /** Optional line — skippable and reversible anytime. */
    val RATIONALE_OPTIONAL: String get() = str(R.string.health_rationale_optional)

    /** What-it-reads line — the four domains, framed as avoiding double logging. */
    val RATIONALE_WHAT_IT_READS: String get() = str(R.string.health_rationale_what_it_reads)

    /** Primary button — the only path to the system permission sheet. */
    val CONTINUE: String get() = str(R.string.health_continue)

    /** Dismiss button — closes the rationale, no nag. */
    val NOT_NOW: String get() = str(R.string.health_not_now)

    // --- Screen C — import states (HealthImportScreen, Plan 04) ---

    /** In-progress line while importing. */
    val IMPORT_IN_PROGRESS: String get() = str(R.string.health_import_in_progress)

    /** Window label when READ_HEALTH_DATA_HISTORY is granted (full history). */
    val WINDOW_LABEL_HISTORY: String get() = str(R.string.health_window_label_history)

    /** Window label when history is denied/not requested (honest 30-day window, AHC-04). */
    val WINDOW_LABEL_30_DAY: String get() = str(R.string.health_window_label_30_day)

    /** Done-with-data confirmation. */
    val IMPORT_DONE: String get() = str(R.string.health_import_done)

    /** Empty-result state — the common first-run outcome (nil-honest ethos). */
    val IMPORT_EMPTY: String get() = str(R.string.health_import_empty)

    /** Optional per-permission status line — truthful, never a nag. */
    val PER_PERMISSION_STATUS: String get() = str(R.string.health_per_permission_status)

    /** Manual re-import action. */
    val REFRESH: String get() = str(R.string.health_refresh)

    // --- Provenance badge (HealthSourceBadge) ---

    /** The source chip shown on any imported value — a pure source tag, never a value claim. */
    val PROVENANCE_BADGE: String get() = str(R.string.health_provenance_badge)

    // --- Denial (graceful, no nag) ---

    /** Denied banner — manual logging is unchanged. */
    val DENIED_BANNER: String get() = str(R.string.health_denied_banner)

    /** Re-open hint — the path stated plainly. */
    val DENIED_REOPEN_HINT: String get() = str(R.string.health_denied_reopen_hint)

    // --- Availability-unavailable states (honest, per getSdkStatus) ---

    /** PROVIDER_UPDATE_REQUIRED — provider not installed (API 28–33). */
    val UNAVAILABLE_NOT_INSTALLED: String get() = str(R.string.health_unavailable_not_installed)

    /** Play deep-link button — install the provider. */
    val GET_ON_PLAY: String get() = str(R.string.health_get_on_play)

    /** PROVIDER_UPDATE_REQUIRED — provider stale, needs update. */
    val UNAVAILABLE_STALE: String get() = str(R.string.health_unavailable_stale)

    /** Play deep-link button — update the provider. */
    val UPDATE_ON_PLAY: String get() = str(R.string.health_update_on_play)

    /** SDK_UNAVAILABLE — impossible on this device (API 26–27); softened, not an error. */
    val UNAVAILABLE_IMPOSSIBLE: String get() = str(R.string.health_unavailable_impossible)

    override val auditableStrings: List<String> get() = listOf(
        ENTRY_LABEL,
        ENTRY_CAPTION,
        RATIONALE_HEADLINE,
        RATIONALE_READ_ONLY,
        RATIONALE_PRIVATE,
        RATIONALE_OPTIONAL,
        RATIONALE_WHAT_IT_READS,
        CONTINUE,
        NOT_NOW,
        IMPORT_IN_PROGRESS,
        WINDOW_LABEL_HISTORY,
        WINDOW_LABEL_30_DAY,
        IMPORT_DONE,
        IMPORT_EMPTY,
        PER_PERMISSION_STATUS,
        REFRESH,
        PROVENANCE_BADGE,
        DENIED_BANNER,
        DENIED_REOPEN_HINT,
        UNAVAILABLE_NOT_INSTALLED,
        GET_ON_PLAY,
        UNAVAILABLE_STALE,
        UPDATE_ON_PLAY,
        UNAVAILABLE_IMPOSSIBLE,
    )
}
