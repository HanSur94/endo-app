// EndoApp (:app) — the registered Day Log editor + accessible BodyMap copy (ATRK-02 / SYMP-02,
// Plan 20-03). The per-screen `AuditableCopy` source the Day Log editor + BodyMap render, registered
// into [CopyAuditRegistry.sources] in the SAME change that introduces the screen (the LOAD-BEARING
// RULE — CLAUDE.md / MEMORY `endo-copy-audit-substring-gate`), so `CopyAuditTest` scans it from birth.
//
// SCOPE: only the strings the Day Log editor + BodyMap actually render. The shared vocabulary (the
// `Not logged` caption, every enum→label map, the SeverityControl strings, the BodyMap
// `severity N of 10` / `not marked` stateDescriptions + the `N/10` summary) already lives in
// [TrackingCopy] and is referenced there — never re-declared here (single-source).
//
// SUBSTRING-GATE CURATION: every string below was hand-scanned against the `ClaimsPolicy` causal /
// imperative / alarmist / gendered / precision lists (case-insensitive SUBSTRING match). The near
// misses this screen watches all pass: `spot`⊅`stop`, `removes`⊅(`reduce`/`improve`), `clear`⊅any,
// `undone`⊅any, `your day`⊅`her`, `Delete`⊅(`detect`/`treat`). `CopyAuditTest` re-scans them from the
// registry so a future edit that reintroduces a trap goes red.
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The fixed Day Log editor + BodyMap strings. Named constants so each composable references a single
 * source; collected in [auditableStrings] for the `CopyAudit` substring scan. The `Not logged`
 * caption, enum labels, and BodyMap `stateDescription` builders are reused from [TrackingCopy] and
 * deliberately NOT re-declared here.
 */
object DayLogCopy : AuditableCopy {

    // --- Section headers (order per UI-SPEC §1: Symptoms → Pain areas → Bleeding → Food → Activity
    //     → Sleep → Medication → Stress → Mood → Note) ---

    val SECTION_SYMPTOMS: String get() = str(R.string.daylog_section_symptoms)
    val SECTION_PAIN: String get() = str(R.string.daylog_section_pain)
    val SECTION_BLEEDING: String get() = str(R.string.daylog_section_bleeding)
    val SECTION_FOOD: String get() = str(R.string.daylog_section_food)
    val SECTION_ACTIVITY: String get() = str(R.string.daylog_section_activity)
    val SECTION_SLEEP: String get() = str(R.string.daylog_section_sleep)
    val SECTION_MEDICATION: String get() = str(R.string.daylog_section_medication)
    val SECTION_STRESS: String get() = str(R.string.daylog_section_stress)
    val SECTION_MOOD: String get() = str(R.string.daylog_section_mood)
    val SECTION_NOTE: String get() = str(R.string.daylog_section_note)

    // --- Top bar ---

    /** The plum Save capsule — maps the draft through the mapper and persists it. */
    val SAVE: String get() = str(R.string.daylog_save)

    /** The cancel / back affordance. */
    val CANCEL: String get() = str(R.string.daylog_cancel)

    // --- Section-specific control labels ---

    /** Bleeding clots toggle. */
    val CLOTS: String get() = str(R.string.daylog_clots)

    /** As-needed pain-relief medication flag. `relief`⊅`relieve` (no trailing "ve"). */
    val PRN: String get() = str(R.string.daylog_prn)

    /** Stress reveal-on-opt-in row label. */
    val STRESS_LOG: String get() = str(R.string.daylog_stress_log)

    /** Stress clear affordance (returns stress to not-logged). */
    val STRESS_CLEAR: String get() = str(R.string.daylog_stress_clear)

    /** Food free-text placeholder. */
    val FOOD_NOTE_PLACEHOLDER: String get() = str(R.string.daylog_food_note_placeholder)

    /** Food footer — the "your own data, not a diary" framing. `spot`⊅`stop`. */
    val FOOD_FOOTER: String get() = str(R.string.daylog_food_footer)

    /** Day-note free-text placeholder. `your day`⊅`her`. */
    val NOTE_PLACEHOLDER: String get() = str(R.string.daylog_note_placeholder)

    // --- Destructive delete (guarded by a confirmation dialog) ---

    /** The destructive delete action, shown ONLY for a day that already has data. */
    val DELETE_DAY: String get() = str(R.string.daylog_delete_day)

    /** The confirmation dialog title. */
    val DELETE_TITLE: String get() = str(R.string.daylog_delete_title)

    /** The confirmation dialog body. `removes`⊅(`reduce`/`improve`); `undone`⊅any. */
    val DELETE_BODY: String get() = str(R.string.daylog_delete_body)

    /** The destructive confirm label. `Delete`⊅(`detect`/`treat`). */
    val DELETE_CONFIRM: String get() = str(R.string.daylog_delete_confirm)

    // --- Accessible BodyMap (front/back toggle + region severity sheet + list fallback) ---

    /** The front/back segmented-toggle group label. */
    val BODY_SIDE: String get() = str(R.string.daylog_body_side)

    /** Front silhouette side. */
    val FRONT: String get() = str(R.string.daylog_front)

    /** Back silhouette side. */
    val BACK: String get() = str(R.string.daylog_back)

    /** The non-visual list-fallback disclosure — the fully-operable no-map path (SYMP-02). */
    val ALL_AREAS: String get() = str(R.string.daylog_all_areas)

    /** The region severity sheet title. */
    val PAIN_AREA: String get() = str(R.string.daylog_pain_area)

    /** The destructive clear-this-region affordance (disabled when unmarked). */
    val CLEAR_AREA: String get() = str(R.string.daylog_clear_area)

    /** The sheet dismiss action. */
    val DONE: String get() = str(R.string.daylog_done)

    override val auditableStrings: List<String> get() = listOf(
        SECTION_SYMPTOMS,
        SECTION_PAIN,
        SECTION_BLEEDING,
        SECTION_FOOD,
        SECTION_ACTIVITY,
        SECTION_SLEEP,
        SECTION_MEDICATION,
        SECTION_STRESS,
        SECTION_MOOD,
        SECTION_NOTE,
        SAVE,
        CANCEL,
        CLOTS,
        PRN,
        STRESS_LOG,
        STRESS_CLEAR,
        FOOD_NOTE_PLACEHOLDER,
        FOOD_FOOTER,
        NOTE_PLACEHOLDER,
        DELETE_DAY,
        DELETE_TITLE,
        DELETE_BODY,
        DELETE_CONFIRM,
        BODY_SIDE,
        FRONT,
        BACK,
        ALL_AREAS,
        PAIN_AREA,
        CLEAR_AREA,
        DONE,
    )
}
