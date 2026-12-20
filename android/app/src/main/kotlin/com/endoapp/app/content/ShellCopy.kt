// The registered user-facing copy for the Phase-19 app shell + consent CTAs — the first
// `AuditableCopy` source in `:app`. Per the LOAD-BEARING RULE (CLAUDE.md / MEMORY
// `endo-copy-audit-substring-gate`), these strings are registered into
// [CopyAuditRegistry.sources] in the SAME change that introduces the screens that render them, so
// `CopyAuditTest` scans them from birth. Every string here is curated verbatim from the
// 19-UI-SPEC §Copywriting curated table and hand-verified against the ClaimsPolicy substring traps.
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The fixed shell/consent strings rendered by `OnboardingScreen`, `ConsentedShell`, and the
 * `ConsentedTab` labels this phase. Exposed as named constants so the composables reference a single
 * source, and collected in [auditableStrings] for the `CopyAudit` substring scan.
 *
 * Onboarding's richer copy (welcome title, disclaimer, privacy, consent explainer) arrives in
 * Plan 04 and registers its own additions here; this object owns only what Plan 02 actually renders.
 */
object ShellCopy : AuditableCopy {

    /** Log tab label. */
    val TAB_LOG: String get() = str(R.string.shell_tab_log)

    /** Insights tab label. */
    val TAB_INSIGHTS: String get() = str(R.string.shell_tab_insights)

    /** Explore tab label. */
    val TAB_EXPLORE: String get() = str(R.string.shell_tab_explore)

    /** Primary consent CTA (the only grant site). */
    val CONSENT_GRANT: String get() = str(R.string.shell_consent_grant)

    /** Low-emphasis decline affordance (explicit, fail-closed no-op). */
    val CONSENT_DECLINE: String get() = str(R.string.shell_consent_decline)

    /** The calm acknowledgement shown after "Not now" — so the decline visibly did something. */
    val CONSENT_DECLINED_NOTE: String get() = str(R.string.shell_consent_declined_note)

    /**
     * Temporary withdraw affordance label rendered by the shell so the withdraw-re-gate invariant is
     * exercisable this phase (the real Settings entry is Phase 20). Registered here — the same change
     * that renders it — so it does not escape the CopyAudit substring gate.
     */
    val WITHDRAW: String get() = str(R.string.shell_withdraw)

    /** Screen-reader label of the spinner shown while the consent state loads. */
    val LOADING: String get() = str(R.string.shell_loading)

    override val auditableStrings: List<String> get() = listOf(
        TAB_LOG,
        TAB_INSIGHTS,
        TAB_EXPLORE,
        CONSENT_GRANT,
        CONSENT_DECLINE,
        CONSENT_DECLINED_NOTE,
        WITHDRAW,
        LOADING,
    )
}
