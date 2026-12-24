// The registered user-facing copy for the Phase-20 Settings surface + medication management — a new
// `AuditableCopy` source in `:app`. Per the LOAD-BEARING RULE (CLAUDE.md / MEMORY
// `endo-copy-audit-substring-gate`), every string here is registered into [CopyAuditRegistry.sources]
// in the SAME change that introduces the Settings screen that renders it, so `CopyAuditTest` scans it
// from birth.
//
// SUBSTRING-GATE NEAR-MISSES (extends the UI-SPEC §7 reword set): the CopyAudit scan is a
// case-insensitive SUBSTRING match against `ClaimsPolicy` (causal / imperative / alarmist / gendered /
// precision). The UI-SPEC §7 reworded three iOS strings (here→dropped, stops→"keeps it out",
// treatment→"hormonal medication") but MISSED that "taken" ⊃ "take" (imperative). The remove-med body
// and the no-meds-in-log line the UI-SPEC specified BOTH carried "taken", so they are reworded here to
// drop the "take" substring (the medication vocabulary is "log it" / "each day", not "taken"):
//   - remove-med body "…logged it as taken stay unchanged." → "…already logged it stay unchanged."
//   - no-meds-in-log  "…to mark it taken each day."         → "…to log it each day."
// The withdraw-consent dialog copy (which legitimately carries "will"/"stop" — the destructive-consent
// legal register) is single-sourced + EXEMPT-scanned as [WithdrawConsentCopy] below, exactly as
// [Disclaimer] / [PrivacyPolicyText] are — NOT added to the curated substring registry (UI-SPEC §7:
// "do NOT introduce a new `stop` into a freshly-curated string").
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The fixed Settings + manage-meds strings rendered by `SettingsScreen`, `ManageMedsSection`, and
 * `AddMedicationSheet` this phase. Exposed as named constants so each composable references a single
 * source, and collected in [auditableStrings] for the `CopyAudit` substring scan.
 *
 * The withdraw-consent BUTTON label is NOT re-declared here — it is already owned + registered by
 * [ShellCopy.WITHDRAW] (Phase 19), and the Settings withdraw control references that. The withdraw
 * DIALOG title/body/keep strings live in the exempt [WithdrawConsentCopy] (the legal register). The
 * reminders section is deliberately NOT here — it is a plan-05 slot, so no notification copy lands this
 * phase.
 */
object SettingsCopy : AuditableCopy {

    /** Settings top-app-bar title. */
    val TITLE: String get() = str(R.string.settings_title)

    // --- Manage meds ---

    /** Manage-meds section header. */
    val MANAGE_MEDS: String get() = str(R.string.settings_manage_meds)

    /** Add-a-medication action label (opens the add sheet). */
    val ADD_MED: String get() = str(R.string.settings_add_med)

    /** No-saved-meds empty-state title. */
    val NO_MEDS_TITLE: String get() = str(R.string.settings_no_meds_title)

    /** No-saved-meds empty-state body. */
    val NO_MEDS_BODY: String get() = str(R.string.settings_no_meds_body)

    /** Add-med form: the required name field label. */
    val MED_NAME: String get() = str(R.string.settings_med_name)

    /** Add-med form: the optional type/note field label. */
    val MED_NOTE: String get() = str(R.string.settings_med_note)

    /** Add-med form / remove-dialog: save action. */
    val SAVE: String get() = str(R.string.settings_save)

    /** Add-med form / remove-dialog: cancel action. */
    val CANCEL: String get() = str(R.string.settings_cancel)

    /** Remove-med confirmation dialog title. */
    val REMOVE_MED_TITLE: String get() = str(R.string.settings_remove_med_title)

    /**
     * Remove-med confirmation body. Reworded off the UI-SPEC §7 "…logged it as taken stay unchanged."
     * because "taken" ⊃ the imperative "take" — the soft-archive keeps prior history valid, stated
     * without the forbidden substring.
     */
    val REMOVE_MED_BODY: String get() = str(R.string.settings_remove_med_body)

    /** Remove-med confirm action (destructive; soft-archives, never hard-deletes). */
    val REMOVE: String get() = str(R.string.settings_remove)

    /**
     * The line the Day-Log/Check-In medication section shows when no meds are saved yet. Reworded off
     * the UI-SPEC §7 "…mark it taken each day." because "taken" ⊃ "take".
     */
    val NO_MEDS_IN_LOG: String get() = str(R.string.settings_no_meds_in_log)

    // --- Cycle tracking off (treatment / suppression state) ---

    /** Cycle-tracking-off toggle label. */
    val CYCLE_OFF: String get() = str(R.string.settings_cycle_off)

    /**
     * Cycle-off footer. The UI-SPEC §7 reworded form (continuous hormonal medication; "then hides"
     * instead of "stops showing") — substring-clean ("usual" ⊅ "use").
     */
    val CYCLE_OFF_FOOTER: String get() = str(R.string.settings_cycle_off_footer)

    // --- Home screen ---

    /** The section with the affirmation switch and the ways to the companions and the progress screen. */
    val HOME_SECTION: String get() = str(R.string.settings_home_section)

    // --- Privacy ---

    /** Privacy row label — opens the Phase-19 `PrivacyPolicyScreen`. */
    val PRIVACY: String get() = str(R.string.settings_privacy)

    override val auditableStrings: List<String> get() = listOf(
        TITLE,
        HOME_SECTION,
        MANAGE_MEDS,
        ADD_MED,
        NO_MEDS_TITLE,
        NO_MEDS_BODY,
        MED_NAME,
        MED_NOTE,
        SAVE,
        CANCEL,
        REMOVE_MED_TITLE,
        REMOVE_MED_BODY,
        REMOVE,
        NO_MEDS_IN_LOG,
        CYCLE_OFF,
        CYCLE_OFF_FOOTER,
        PRIVACY,
    )
}

/**
 * The withdraw-consent DIALOG copy (the destructive-consent legal register) — single-sourced and
 * EXEMPT from the curated `CopyAudit` substring scan (deliberately NOT in [CopyAuditRegistry.sources]),
 * exactly like [Disclaimer.text] / [PrivacyPolicyText.body].
 *
 * [BODY] legitimately CONTAINS the causal/imperative substrings "will" and "stop" — it states, in the
 * plain legal register the GDPR withdraw affordance requires, what the app does when consent is
 * withdrawn. Adding it to the curated registry would false-flag the forbidden-token gate (UI-SPEC §7:
 * "`stop` is only forbidden as a curated-copy substring … do NOT introduce a new `stop` into a
 * freshly-curated string"). Instead it is pinned by its own render + must-contain assertions in
 * `SettingsScreenTest` (mirroring how `DisclaimerTest` pins [Disclaimer]).
 *
 * The confirm-button label reuses [ShellCopy.WITHDRAW] (already registered); only the dialog
 * title / body / keep-action live here.
 */
object WithdrawConsentCopy {

    /** Withdraw-consent confirmation dialog title. */
    val TITLE: String get() = str(R.string.withdraw_title)

    /**
     * The plain-language destructive-consent explanation (GDPR withdraw). Legitimately carries the
     * "will"/"stop" legal register — exempt-scanned, never in the curated registry.
     */
    val BODY: String get() = str(R.string.legal_withdraw_body)

    /** The non-destructive cancel action — keep consent, dismiss the dialog. */
    val KEEP: String get() = str(R.string.withdraw_keep)
}
