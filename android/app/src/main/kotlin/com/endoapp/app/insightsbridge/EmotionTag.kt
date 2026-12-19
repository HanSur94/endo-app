// EndoApp (:app) — the feelings a day can carry. Kotlin port of `Sources/EndoApp/Domain/EmotionTag.swift`.
//
// Backing convention (shared with iOS, so a backup file opens on both): one `FactorReading` row per
// feeling, `kindRaw` = `FactorKind.EMOTION.raw`, `valueRaw` = the tag's raw (the Swift case name).
//
// A feeling is a plain word the person picks, never a score and never an assessment.
package com.endoapp.app.insightsbridge

/** A feeling logged for a day (multi-select). The raws equal the Swift case names verbatim. */
enum class EmotionTag(val raw: String, val group: Group) {
    SAD("sad", Group.HEAVY),
    TEARFUL("tearful", Group.HEAVY),
    ANXIOUS("anxious", Group.HEAVY),
    WORRIED("worried", Group.HEAVY),
    IRRITABLE("irritable", Group.HEAVY),
    ANGRY("angry", Group.HEAVY),
    FRUSTRATED("frustrated", Group.HEAVY),
    OVERWHELMED("overwhelmed", Group.HEAVY),
    LONELY("lonely", Group.HEAVY),
    HOPELESS("hopeless", Group.HEAVY),
    NUMB("numb", Group.HEAVY),
    DRAINED("drained", Group.HEAVY),
    SELF_CONSCIOUS("selfConscious", Group.HEAVY),
    CALM("calm", Group.LIGHT),
    CONTENT("content", Group.LIGHT),
    HAPPY("happy", Group.LIGHT),
    GRATEFUL("grateful", Group.LIGHT),
    HOPEFUL("hopeful", Group.LIGHT),
    PROUD("proud", Group.LIGHT),
    ENERGETIC("energetic", Group.LIGHT),
    CONNECTED("connected", Group.LIGHT),
    RELIEVED("relieved", Group.LIGHT);

    /** The two groups the picker shows. A grouping for layout only — nothing is scored or summed. */
    enum class Group { HEAVY, LIGHT }

    companion object {
        /** Defensive decode: an unknown or `null` raw is `null`. A tag from a newer app version is not
         *  shown here, and no other word is put in its place. */
        fun fromRawOrNull(raw: String?): EmotionTag? = entries.firstOrNull { it.raw == raw }

        fun tagsIn(group: Group): List<EmotionTag> = entries.filter { it.group == group }
    }
}
