// The registered "arrives soon" placeholder copy for the three consented-shell tabs — the second
// `AuditableCopy` source in `:app` (after `ShellCopy`). Per the LOAD-BEARING RULE (CLAUDE.md /
// MEMORY `endo-copy-audit-substring-gate`), these nine strings are registered into
// [CopyAuditRegistry.sources] in the SAME change that introduces the placeholders that render them,
// so `CopyAuditTest` scans them from birth. Every string is transcribed verbatim from the
// 19-UI-SPEC §Copywriting curated table and hand-verified against the ClaimsPolicy substring traps
// (notably: "update"/"coming"/"arrives" are clean; no "start"/"use"/"her" host words).
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The honest placeholder strings the Log / Insights / Explore tabs render THIS phase — an eyebrow +
 * heading + body per tab, marking each tab as "arrives soon" until the owning phase fills it. The
 * real content is deferred per the CONTEXT/UI-SPEC:
 *
 *  - Log      → **Phase 20** (daily tracking).
 *  - Insights → **Phase 22** (insights over the user's own data).
 *  - Explore  → **Phase 22** (charts + overlays).
 *
 * Registered in [CopyAuditRegistry.sources] in THIS change so the placeholder copy is audited from
 * birth. Curated to dodge the ClaimsPolicy forbidden substrings (no causal / imperative / alarmist /
 * gendered / false-precision token).
 */
object PlaceholderCopy : AuditableCopy {

    // --- Log tab (filled in Phase 20) ---

    /** Log placeholder eyebrow. */
    val LOG_EYEBROW: String get() = str(R.string.placeholder_log_eyebrow)

    /** Log placeholder heading. */
    val LOG_HEADING: String get() = str(R.string.placeholder_log_heading)

    /** Log placeholder body. */
    val LOG_BODY: String get() = str(R.string.placeholder_log_body)

    // --- Insights tab (filled in Phase 22) ---

    /** Insights placeholder eyebrow. */
    val INSIGHTS_EYEBROW: String get() = str(R.string.placeholder_insights_eyebrow)

    /** Insights placeholder heading. */
    val INSIGHTS_HEADING: String get() = str(R.string.placeholder_insights_heading)

    /** Insights placeholder body. */
    val INSIGHTS_BODY: String get() = str(R.string.placeholder_insights_body)

    // --- Explore tab (filled in Phase 22) ---

    /** Explore placeholder eyebrow. */
    val EXPLORE_EYEBROW: String get() = str(R.string.placeholder_explore_eyebrow)

    /** Explore placeholder heading. */
    val EXPLORE_HEADING: String get() = str(R.string.placeholder_explore_heading)

    /** Explore placeholder body. */
    val EXPLORE_BODY: String get() = str(R.string.placeholder_explore_body)

    override val auditableStrings: List<String> get() = listOf(
        LOG_EYEBROW,
        LOG_HEADING,
        LOG_BODY,
        INSIGHTS_EYEBROW,
        INSIGHTS_HEADING,
        INSIGHTS_BODY,
        EXPLORE_EYEBROW,
        EXPLORE_HEADING,
        EXPLORE_BODY,
    )
}
