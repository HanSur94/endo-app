// The registered user-facing copy for the Phase-19 Bloom onboarding + consent flow — the third
// `AuditableCopy` source in `:app` (after `ShellCopy` + `PlaceholderCopy`). Per the LOAD-BEARING RULE
// (CLAUDE.md / MEMORY `endo-copy-audit-substring-gate`), these strings are registered into
// [CopyAuditRegistry.sources] in the SAME change that introduces the screen that renders them, so
// `CopyAuditTest` scans them from birth. Every string is transcribed VERBATIM from the 19-UI-SPEC
// §Copywriting curated table (pre-verified against the ClaimsPolicy forbidden substrings).
//
// SINGLE-SOURCE NOTE: the "I consent" / "Not now" button labels are NOT re-declared here — they are
// already owned + registered by [ShellCopy.CONSENT_GRANT] / [ShellCopy.CONSENT_DECLINE] (Plan 02),
// and `OnboardingScreen` references those. Duplicating them would invite drift; the audit already
// covers them. The two long-form legal constants (`Disclaimer.text`, `PrivacyPolicyText.body`) are
// likewise NOT here — they are single-sourced + exempt-scanned with their own must-contain tests.
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.terminology.BleedingTerm

/**
 * The fixed onboarding/consent chrome strings rendered by `OnboardingScreen` this phase: the hero
 * title + welcome body, the privacy link, the consent section heading + explainer, and the
 * consent-write error string. Exposed as named constants so the composable references a single
 * source, and collected in [auditableStrings] for the `CopyAudit` substring scan.
 */
object OnboardingCopy : AuditableCopy {

    /** Hero title. */
    val HERO_TITLE: String get() = str(R.string.onboarding_hero_title)

    /** Warm, validating, non-clinical welcome body, with the person's word for bleeding in it. */
    fun welcomeBody(term: BleedingTerm): String = str(R.string.onboarding_welcome_body, TerminologyCopy.noun(term))

    /** Privacy link label — opens the offline `PrivacyPolicyScreen` BEFORE the consent action. */
    val PRIVACY_LINK: String get() = str(R.string.onboarding_privacy_link)

    /** Consent section heading. */
    val CONSENT_HEADING: String get() = str(R.string.onboarding_consent_heading)

    /** Plain-language consent explainer (on-device, no account, no cloud; withdraw anytime). */
    val CONSENT_EXPLAINER: String get() = str(R.string.onboarding_consent_explainer)

    /** Error shown if persisting the consent choice fails (the consent-write failure path). */
    val CONSENT_WRITE_ERROR: String get() = str(R.string.onboarding_consent_write_error)

    override val auditableStrings: List<String> get() = listOf(
        HERO_TITLE,
        *BleedingTerm.entries.map(::welcomeBody).toTypedArray(),
        PRIVACY_LINK,
        CONSENT_HEADING,
        CONSENT_EXPLAINER,
        CONSENT_WRITE_ERROR,
    )
}
