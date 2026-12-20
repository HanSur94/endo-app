// EndoApp (:app) — the registered Daily Check-In copy (ATRK-01, Plan 20-02). The per-screen
// `AuditableCopy` source the fast-log flow renders, registered into [CopyAuditRegistry.sources] in the
// SAME change that introduces the screen (the LOAD-BEARING RULE — CLAUDE.md / MEMORY
// `endo-copy-audit-substring-gate`), so `CopyAuditTest` scans it from birth.
//
// SCOPE: only the strings the Daily Check-In screen actually renders. The shared vocabulary (the
// `Not logged` caption, the `Daily check-in` title/CTA, every enum→label map, the SeverityControl
// strings) already lives in [TrackingCopy] and is referenced there — never re-declared here
// (single-source). Day Log / Settings / reminder copy lands in their own later plans' `…Copy` objects.
//
// SUBSTRING-GATE CURATION: every string below was hand-scanned against the `ClaimsPolicy` causal /
// imperative / alarmist / gendered / precision lists (case-insensitive SUBSTRING match). The classic
// near-misses this phase watches — `usual`⊅`use`, `never`⊅`her`, `carried over`⊅`her`,
// `relief`⊅`relieve`, `stress`⊅`treat` — all pass; `CheckInCopyAuditTest` re-scans them from the
// registry so a future edit that reintroduces a trap goes red.
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The fixed Daily Check-In strings. Named constants so each composable references a single source;
 * collected in [auditableStrings] for the `CopyAudit` substring scan. The title/CTA + not-logged
 * caption are reused from [TrackingCopy] and deliberately NOT re-declared here.
 */
object CheckInCopy : AuditableCopy {

    // --- Top bar ---

    /** The confirm action — commits touched sections and dismisses (fast-log, nothing mandatory). */
    val DONE: String get() = str(R.string.checkin_done)

    /** The cancel / back affordance (dismisses without recording anything). */
    val CANCEL: String get() = str(R.string.checkin_cancel)

    // --- Same as yesterday (sticky CONTEXT only — never symptoms/bleeding) ---

    /** The prefill affordance — brings back yesterday's sticky context. */
    val SAME_AS_YESTERDAY: String get() = str(R.string.checkin_same_as_yesterday)

    /** The subtitle making the sticky-context-only contract explicit. `usual`⊅`use`; `never`⊅`her`. */
    val SAME_AS_YESTERDAY_SUBTITLE: String get() = str(R.string.checkin_same_as_yesterday_subtitle)

    // --- Empty-confirm adherence note (records the marker, invents nothing) ---

    /** The inline note shown after an empty confirm — an honest adherence acknowledgement. */
    val CHECKED_IN_NOTE: String get() = str(R.string.checkin_checked_in_note)

    // --- Section headers (order per UI-SPEC §1) ---

    val SECTION_SYMPTOMS: String get() = str(R.string.checkin_section_symptoms)
    val SECTION_FOOD: String get() = str(R.string.checkin_section_food)
    val SECTION_ACTIVITY: String get() = str(R.string.checkin_section_activity)
    val SECTION_SLEEP: String get() = str(R.string.checkin_section_sleep)
    val SECTION_MEDICATION: String get() = str(R.string.checkin_section_medication)
    val SECTION_STRESS: String get() = str(R.string.checkin_section_stress)
    val SECTION_MOOD: String get() = str(R.string.checkin_section_mood)
    val SECTION_BLEEDING: String get() = str(R.string.checkin_section_bleeding)

    // --- Section-specific control labels ---

    /** Bleeding clots toggle. */
    val CLOTS: String get() = str(R.string.checkin_clots)

    /** As-needed pain-relief medication flag. `relief`⊅`relieve` (no trailing "ve"). */
    val PRN: String get() = str(R.string.checkin_prn)

    /** Stress reveal-on-opt-in row label. `stress`⊅`treat`. */
    val STRESS_LOG: String get() = str(R.string.checkin_stress_log)

    /** Stress clear affordance (returns stress to not-logged). */
    val STRESS_CLEAR: String get() = str(R.string.checkin_stress_clear)

    /** Food free-text placeholder. */
    val FOOD_NOTE_PLACEHOLDER: String get() = str(R.string.checkin_food_note_placeholder)

    override val auditableStrings: List<String> get() = listOf(
        DONE,
        CANCEL,
        SAME_AS_YESTERDAY,
        SAME_AS_YESTERDAY_SUBTITLE,
        CHECKED_IN_NOTE,
        SECTION_SYMPTOMS,
        SECTION_FOOD,
        SECTION_ACTIVITY,
        SECTION_SLEEP,
        SECTION_MEDICATION,
        SECTION_STRESS,
        SECTION_MOOD,
        SECTION_BLEEDING,
        CLOTS,
        PRN,
        STRESS_LOG,
        STRESS_CLEAR,
        FOOD_NOTE_PLACEHOLDER,
    )
}
