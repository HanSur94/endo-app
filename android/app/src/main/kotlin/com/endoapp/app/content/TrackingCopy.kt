// The registered SHARED, cross-screen tracking vocabulary for Phase 20 — the fourth `AuditableCopy`
// source in `:app` (after ShellCopy + PlaceholderCopy + OnboardingCopy). Per the LOAD-BEARING RULE
// (CLAUDE.md / MEMORY `endo-copy-audit-substring-gate`), these strings are registered into
// [CopyAuditRegistry.sources] in the SAME change that introduces the foundation + shared controls
// that render them, so `CopyAuditTest` scans them from birth.
//
// SCOPE: only the SHARED strings the Phase-20 foundation + shared controls render — the not-logged
// caption, the SeverityControl + BodyMap value strings, the shared control labels, the Log-home
// chrome, and the enum→label vocabularies. PER-SCREEN copy (Check-In / Day Log / Settings /
// reminder) lands in each later plan's own `…Copy : AuditableCopy` object, registered there.
//
// SINGLE-SOURCE NOTE: the Log-home eyebrow "Log" is NOT re-declared here — it is already owned by
// [ShellCopy.TAB_LOG] (and [PlaceholderCopy.LOG_EYEBROW]); `LogHomeScreen` references `ShellCopy`.
//
// SUBSTRING-GATE NEAR-MISSES (extends the UI-SPEC §7 reword set): the CopyAudit scan is a
// case-insensitive SUBSTRING match against `ClaimsPolicy` (causal/imperative/alarmist/gendered/
// precision). Two enum labels the UI-SPEC §7 table specified VERBATIM collide with the imperative
// list and are reworded here (raw enum values — the parity contract — are untouched; only the
// display labels live in this object):
//   - BodyRegion.SHOULDER "Shoulder" ⊃ "should" → reworded to "Neck / collarbone" (front-top region).
//   - BodyRegion.SHOULDER_LEFT / SHOULDER_RIGHT (iOS "Left shoulder" / "Right shoulder", same "should"
//     collision) → reworded to "Left collarbone / upper arm" / "Right collarbone / upper arm". Every
//     other finer-area label (quick 261212-dar) is the iOS `plainLabel` verbatim.
//   - SymptomType.GI_ENDO_BELLY "Bloating / nausea / gut": "nausea" ⊃ "use" → reworded "queasy".
// The three the UI-SPEC already reworded (here→dropped, stops→"keeps it out", treatment→"hormonal
// medication") are per-screen strings and land in later plans; none are reintroduced here.
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.insightsbridge.EmotionTag
import com.endoapp.insights.ActivityIntensity
import com.endoapp.insights.ActivityType
import com.endoapp.insights.BodyRegion
import com.endoapp.insights.FlowIntensity
import com.endoapp.insights.FoodTag
import com.endoapp.insights.InsightConfidence
import com.endoapp.insights.SleepQuality
import com.endoapp.insights.SymptomType

/**
 * The shared, registered Phase-20 tracking vocabulary rendered by the foundation host, the shared
 * `SeverityControl`, the section rows, and (by reference) every later tracking screen. Exposed as
 * named constants + enum→label maps so each composable references a single source, and collected in
 * [auditableStrings] for the `CopyAudit` substring scan.
 *
 * The `severityReadout` / `severityStateDescription` / `severitySummary` builders are pure format
 * functions; representative sampled outputs are contributed to [auditableStrings] so their format
 * strings are scanned too.
 */
object TrackingCopy : AuditableCopy {

    // --- Honesty caption (the shared "not logged" seam, absence ≠ 0) ---

    /** The shared caption every untouched optional factor section renders — NEVER a 0. */
    val NOT_LOGGED: String get() = str(R.string.tracking_not_logged)

    // --- SeverityControl ---

    /** The SeverityControl label. */
    val SEVERITY: String get() = str(R.string.tracking_severity)

    /** The `N/10` severity readout (e.g. "Severity 7/10"). Pure builder; sampled in [auditableStrings]. */
    fun severityReadout(n: Int): String = str(R.string.tracking_severity_readout, n)

    /** Severity preset chip — the low end (maps to 3). */
    val SEVERITY_PRESET_MILD: String get() = str(R.string.tracking_severity_preset_mild)

    /** Severity preset chip — the middle (maps to 6). */
    val SEVERITY_PRESET_MODERATE: String get() = str(R.string.tracking_severity_preset_moderate)

    /** Severity preset chip — the high end (maps to 9). */
    val SEVERITY_PRESET_SEVERE: String get() = str(R.string.tracking_severity_preset_severe)

    // --- Shared control labels (reused across the factor sections) ---

    /** Activity duration label. */
    val DURATION: String get() = str(R.string.tracking_duration)

    /** Sleep hours label. */
    val HOURS: String get() = str(R.string.tracking_hours)

    /** Sleep quality label. */
    val QUALITY: String get() = str(R.string.tracking_quality)

    /** Activity / general intensity label. */
    val INTENSITY: String get() = str(R.string.tracking_intensity)

    // --- BodyMap value strings (TalkBack stateDescription + summary readouts) ---

    /** TalkBack `stateDescription` for a marked region — "severity N of 10". Pure builder. */
    fun severityStateDescription(n: Int): String = str(R.string.tracking_severity_state_description, n)

    /** TalkBack `stateDescription` for an unmarked region. */
    val NOT_MARKED: String get() = str(R.string.tracking_not_marked)

    /** Marked-summary pill value — "N/10". Pure builder. */
    fun severitySummary(n: Int): String = str(R.string.tracking_severity_readout, n)

    /** The unset stepper/read-out em-dash. */
    val UNSET_READOUT: String get() = str(R.string.tracking_unset_readout)

    // --- Log-home chrome (eyebrow reuses ShellCopy.TAB_LOG — not re-declared) ---

    /** The Log-home serif greeting heading. */
    val GREETING: String get() = str(R.string.tracking_greeting)

    /** The prominent primary CTA — opens Daily Check-In. */
    val CHECK_IN_CTA: String get() = str(R.string.tracking_check_in_cta)

    /** The always-visible secondary CTA — opens the full Day Log editor for today (pain map + factors). */
    val LOG_TODAY_CTA: String get() = str(R.string.tracking_log_today_cta)

    // --- Home cycle card (iOS CycleSummaryCopy parity; off/day/window strings reuse ReportCopy) ---

    /** The cycle card eyebrow. */
    val CYCLE_EYEBROW: String get() = str(R.string.tracking_cycle_eyebrow)

    /** The honest sparse state — never a fabricated or 28-day default cycle. */
    val CYCLE_NOT_ENOUGH_DATA: String get() = str(R.string.tracking_cycle_not_enough_data)

    /** The basis note under a derived estimate. */
    val CYCLE_BASIS: String get() = str(R.string.tracking_cycle_basis)

    /** A plain confidence word for the estimate (never a number or percentage). */
    fun cycleConfidenceWord(confidence: InsightConfidence): String = when (confidence) {
        InsightConfidence.HIGH -> str(R.string.tracking_cycle_confidence_high)
        InsightConfidence.MEDIUM -> str(R.string.tracking_cycle_confidence_medium)
        InsightConfidence.LOW, InsightConfidence.NONE -> str(R.string.tracking_cycle_confidence_low)
    }

    /** The "log a past day" affordance label. */
    val LOG_PAST_DAY: String get() = str(R.string.tracking_log_past_day)

    /** Honest empty-state title when no days are logged yet. */
    val EMPTY_TITLE: String get() = str(R.string.tracking_empty_title)

    /** Honest empty-state body (dodges the imperative "start"/"use" + gendered "her" traps). */
    val EMPTY_BODY: String get() = str(R.string.tracking_empty_body)

    // --- Enum → user-facing label vocabularies (raw values are the parity contract; labels are here) ---

    /** SymptomType (11) → label. `GI_ENDO_BELLY` reworded off "nausea" (⊃ "use"). */
    val symptomLabels: Map<SymptomType, String> get() = mapOf(
        SymptomType.PELVIC_PAIN to str(R.string.tracking_symptom_pelvic_pain),
        SymptomType.DYSMENORRHEA to str(R.string.tracking_symptom_dysmenorrhea),
        SymptomType.DYSPAREUNIA to str(R.string.tracking_symptom_dyspareunia),
        SymptomType.GI_ENDO_BELLY to str(R.string.tracking_symptom_gi_endo_belly),
        SymptomType.URINARY to str(R.string.tracking_symptom_urinary),
        SymptomType.FATIGUE to str(R.string.tracking_symptom_fatigue),
        SymptomType.BRAIN_FOG to str(R.string.tracking_symptom_brain_fog),
        SymptomType.LOW_MOOD to str(R.string.tracking_symptom_low_mood),
        SymptomType.HEADACHE to str(R.string.tracking_symptom_headache),
        SymptomType.BACK_LEG_PAIN to str(R.string.tracking_symptom_back_leg_pain),
        SymptomType.OTHER to str(R.string.tracking_symptom_other),
    )

    /** BodyRegion (36) → label. `SHOULDER` and the `SHOULDER_LEFT`/`SHOULDER_RIGHT` pair are reworded
     *  off "shoulder" (⊃ "should"); the rest mirror the iOS `BodyRegion.plainLabel` verbatim. */
    val bodyRegionLabels: Map<BodyRegion, String> get() = mapOf(
        BodyRegion.LOWER_ABDOMEN_PELVIS to str(R.string.tracking_body_region_lower_abdomen_pelvis),
        BodyRegion.LOWER_QUADRANT_LEFT to str(R.string.tracking_body_region_lower_quadrant_left),
        BodyRegion.LOWER_QUADRANT_RIGHT to str(R.string.tracking_body_region_lower_quadrant_right),
        BodyRegion.LOWER_BACK to str(R.string.tracking_body_region_lower_back),
        BodyRegion.HIPS to str(R.string.tracking_body_region_hips),
        BodyRegion.UPPER_THIGHS to str(R.string.tracking_body_region_upper_thighs),
        BodyRegion.RECTAL_BOWEL to str(R.string.tracking_body_region_rectal_bowel),
        BodyRegion.BLADDER to str(R.string.tracking_body_region_bladder),
        BodyRegion.CHEST_DIAPHRAGM to str(R.string.tracking_body_region_chest_diaphragm),
        BodyRegion.SHOULDER to str(R.string.tracking_body_region_shoulder),
        BodyRegion.HEAD to str(R.string.tracking_body_region_head),
        BodyRegion.NECK to str(R.string.tracking_body_region_neck),
        BodyRegion.SHOULDER_LEFT to str(R.string.tracking_body_region_shoulder_left),
        BodyRegion.SHOULDER_RIGHT to str(R.string.tracking_body_region_shoulder_right),
        BodyRegion.UPPER_BACK to str(R.string.tracking_body_region_upper_back),
        BodyRegion.MID_BACK to str(R.string.tracking_body_region_mid_back),
        BodyRegion.RIBS_LEFT to str(R.string.tracking_body_region_ribs_left),
        BodyRegion.RIBS_RIGHT to str(R.string.tracking_body_region_ribs_right),
        BodyRegion.UPPER_ABDOMEN to str(R.string.tracking_body_region_upper_abdomen),
        BodyRegion.MID_ABDOMEN to str(R.string.tracking_body_region_mid_abdomen),
        BodyRegion.FLANK_LEFT to str(R.string.tracking_body_region_flank_left),
        BodyRegion.FLANK_RIGHT to str(R.string.tracking_body_region_flank_right),
        BodyRegion.GROIN_LEFT to str(R.string.tracking_body_region_groin_left),
        BodyRegion.GROIN_RIGHT to str(R.string.tracking_body_region_groin_right),
        BodyRegion.PELVIC_FLOOR to str(R.string.tracking_body_region_pelvic_floor),
        BodyRegion.SACRUM_TAILBONE to str(R.string.tracking_body_region_sacrum_tailbone),
        BodyRegion.HIP_LEFT to str(R.string.tracking_body_region_hip_left),
        BodyRegion.HIP_RIGHT to str(R.string.tracking_body_region_hip_right),
        BodyRegion.BUTTOCK_LEFT to str(R.string.tracking_body_region_buttock_left),
        BodyRegion.BUTTOCK_RIGHT to str(R.string.tracking_body_region_buttock_right),
        BodyRegion.THIGH_LEFT to str(R.string.tracking_body_region_thigh_left),
        BodyRegion.THIGH_RIGHT to str(R.string.tracking_body_region_thigh_right),
        BodyRegion.BACK_THIGH_LEFT to str(R.string.tracking_body_region_back_thigh_left),
        BodyRegion.BACK_THIGH_RIGHT to str(R.string.tracking_body_region_back_thigh_right),
        BodyRegion.LOWER_LEG_LEFT to str(R.string.tracking_body_region_lower_leg_left),
        BodyRegion.LOWER_LEG_RIGHT to str(R.string.tracking_body_region_lower_leg_right),
    )

    /** FoodTag (9) → label. */
    val foodTagLabels: Map<FoodTag, String> get() = mapOf(
        FoodTag.DAIRY to str(R.string.tracking_food_tag_dairy),
        FoodTag.GLUTEN_WHEAT to str(R.string.tracking_food_tag_gluten_wheat),
        FoodTag.CAFFEINE to str(R.string.tracking_food_tag_caffeine),
        FoodTag.ALCOHOL to str(R.string.tracking_food_tag_alcohol),
        FoodTag.HIGH_SUGAR to str(R.string.tracking_food_tag_high_sugar),
        FoodTag.HIGH_FODMAP to str(R.string.tracking_food_tag_high_fodmap),
        FoodTag.RED_PROCESSED_MEAT to str(R.string.tracking_food_tag_red_processed_meat),
        FoodTag.LARGE_MEAL to str(R.string.tracking_food_tag_large_meal),
        FoodTag.OTHER to str(R.string.tracking_food_tag_other),
    )

    /** ActivityType (19) → label. Pickers render these in `ActivityType.pickerOrder` ("Something else" last). */
    val activityTypeLabels: Map<ActivityType, String> get() = mapOf(
        ActivityType.WALKING to str(R.string.tracking_activity_type_walking),
        ActivityType.CARDIO to str(R.string.tracking_activity_type_cardio),
        ActivityType.STRENGTH to str(R.string.tracking_activity_type_strength),
        ActivityType.YOGA_STRETCHING to str(R.string.tracking_activity_type_yoga_stretching),
        ActivityType.OTHER to str(R.string.tracking_activity_type_other),
        ActivityType.CLIMBING to str(R.string.tracking_activity_type_climbing),
        ActivityType.RUNNING to str(R.string.tracking_activity_type_running),
        ActivityType.CYCLING to str(R.string.tracking_activity_type_cycling),
        ActivityType.SWIMMING to str(R.string.tracking_activity_type_swimming),
        ActivityType.HIKING to str(R.string.tracking_activity_type_hiking),
        ActivityType.PILATES to str(R.string.tracking_activity_type_pilates),
        ActivityType.PELVIC_FLOOR to str(R.string.tracking_activity_type_pelvic_floor),
        ActivityType.DANCING to str(R.string.tracking_activity_type_dancing),
        ActivityType.TEAM_SPORTS to str(R.string.tracking_activity_type_team_sports),
        ActivityType.RACKET_SPORTS to str(R.string.tracking_activity_type_racket_sports),
        ActivityType.MARTIAL_ARTS to str(R.string.tracking_activity_type_martial_arts),
        ActivityType.HORSE_RIDING to str(R.string.tracking_activity_type_horse_riding),
        ActivityType.WINTER_SPORTS to str(R.string.tracking_activity_type_winter_sports),
        ActivityType.WATER_SPORTS to str(R.string.tracking_activity_type_water_sports),
    )

    /** ActivityIntensity (3) → label. */
    val activityIntensityLabels: Map<ActivityIntensity, String> get() = mapOf(
        ActivityIntensity.LOW to str(R.string.tracking_activity_intensity_low),
        ActivityIntensity.MEDIUM to str(R.string.tracking_activity_intensity_medium),
        ActivityIntensity.HIGH to str(R.string.tracking_activity_intensity_high),
    )

    /** SleepQuality (3) → label. */
    val sleepQualityLabels: Map<SleepQuality, String> get() = mapOf(
        SleepQuality.POOR to str(R.string.tracking_sleep_quality_poor),
        SleepQuality.OKAY to str(R.string.tracking_sleep_quality_okay),
        SleepQuality.GOOD to str(R.string.tracking_sleep_quality_good),
    )

    /** FlowIntensity (4) → label. */
    val flowIntensityLabels: Map<FlowIntensity, String> get() = mapOf(
        FlowIntensity.SPOTTING to str(R.string.tracking_flow_intensity_spotting),
        FlowIntensity.LIGHT to str(R.string.tracking_flow_intensity_light),
        FlowIntensity.MEDIUM to str(R.string.tracking_flow_intensity_medium),
        FlowIntensity.HEAVY to str(R.string.tracking_flow_intensity_heavy),
    )

    /** Mood 1–5 scale → label (there is no real "0" mood; nil = not logged). */
    val moodLabels: Map<Int, String> get() = mapOf(
        1 to str(R.string.tracking_mood_1),
        2 to str(R.string.tracking_mood_2),
        3 to str(R.string.tracking_mood_3),
        4 to str(R.string.tracking_mood_4),
        5 to str(R.string.tracking_mood_5),
    )

    // --- Feelings (the same words as the iOS app) ---
    val SECTION_EMOTIONS: String get() = str(R.string.tracking_section_emotions)
    val EMOTIONS_FOOTER: String get() = str(R.string.tracking_emotions_footer)

    val emotionGroupTitles: Map<EmotionTag.Group, String> get() = mapOf(
        EmotionTag.Group.HEAVY to str(R.string.tracking_emotion_group_heavy),
        EmotionTag.Group.LIGHT to str(R.string.tracking_emotion_group_light),
    )

    val emotionLabels: Map<EmotionTag, String> get() = mapOf(
        EmotionTag.SAD to str(R.string.tracking_emotion_sad),
        EmotionTag.TEARFUL to str(R.string.tracking_emotion_tearful),
        EmotionTag.ANXIOUS to str(R.string.tracking_emotion_anxious),
        EmotionTag.WORRIED to str(R.string.tracking_emotion_worried),
        EmotionTag.IRRITABLE to str(R.string.tracking_emotion_irritable),
        EmotionTag.ANGRY to str(R.string.tracking_emotion_angry),
        EmotionTag.FRUSTRATED to str(R.string.tracking_emotion_frustrated),
        EmotionTag.OVERWHELMED to str(R.string.tracking_emotion_overwhelmed),
        EmotionTag.LONELY to str(R.string.tracking_emotion_lonely),
        EmotionTag.HOPELESS to str(R.string.tracking_emotion_hopeless),
        EmotionTag.NUMB to str(R.string.tracking_emotion_numb),
        EmotionTag.DRAINED to str(R.string.tracking_emotion_drained),
        EmotionTag.SELF_CONSCIOUS to str(R.string.tracking_emotion_self_conscious),
        EmotionTag.CALM to str(R.string.tracking_emotion_calm),
        EmotionTag.CONTENT to str(R.string.tracking_emotion_content),
        EmotionTag.HAPPY to str(R.string.tracking_emotion_happy),
        EmotionTag.GRATEFUL to str(R.string.tracking_emotion_grateful),
        EmotionTag.HOPEFUL to str(R.string.tracking_emotion_hopeful),
        EmotionTag.PROUD to str(R.string.tracking_emotion_proud),
        EmotionTag.ENERGETIC to str(R.string.tracking_emotion_energetic),
        EmotionTag.CONNECTED to str(R.string.tracking_emotion_connected),
        // iOS says "Relieved"; the copy audit here scans for the claim verb "relieve" as a substring, so
        // this side uses the noun (`relief`⊅`relieve`). The stored raw is the same on both.
        EmotionTag.RELIEVED to str(R.string.tracking_emotion_relieved),
    )

    override val auditableStrings: List<String> get() = buildList {
        add(NOT_LOGGED)
        add(SEVERITY)
        add(SEVERITY_PRESET_MILD)
        add(SEVERITY_PRESET_MODERATE)
        add(SEVERITY_PRESET_SEVERE)
        add(DURATION)
        add(HOURS)
        add(QUALITY)
        add(INTENSITY)
        add(NOT_MARKED)
        add(UNSET_READOUT)
        add(GREETING)
        add(CHECK_IN_CTA)
        add(LOG_TODAY_CTA)
        add(LOG_PAST_DAY)
        add(CYCLE_EYEBROW)
        add(CYCLE_NOT_ENOUGH_DATA)
        add(CYCLE_BASIS)
        InsightConfidence.entries.forEach { add(cycleConfidenceWord(it)) }
        add(EMPTY_TITLE)
        add(EMPTY_BODY)
        // Representative sampled builder outputs (0 / mid / max) so their format strings are scanned.
        add(severityReadout(0)); add(severityReadout(5)); add(severityReadout(10))
        add(severityStateDescription(0)); add(severityStateDescription(5)); add(severityStateDescription(10))
        add(severitySummary(0)); add(severitySummary(10))
        // Every enum label value.
        addAll(symptomLabels.values)
        addAll(bodyRegionLabels.values)
        addAll(foodTagLabels.values)
        addAll(activityTypeLabels.values)
        addAll(activityIntensityLabels.values)
        addAll(sleepQualityLabels.values)
        addAll(flowIntensityLabels.values)
        addAll(moodLabels.values)
        add(SECTION_EMOTIONS); add(EMOTIONS_FOOTER)
        addAll(emotionGroupTitles.values)
        addAll(emotionLabels.values)
    }
}
