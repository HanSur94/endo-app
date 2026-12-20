// EndoInsights (:insights) — the package-local snapshot-facing enums.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/SnapshotEnums.swift`. These are
// pure-JVM value enums (no android./androidx.). Each Kotlin case name may be idiomatic
// UPPER_SNAKE, but the `raw: String` is LOAD-BEARING: it equals the Swift case name VERBATIM
// (the Swift enums are `enum X: String` with no explicit `= "..."`, so raw == case name). That
// raw string is the parity contract — it feeds `signalKey`, Room columns, and export JSON, and
// is drift-guarded by EnumRawValueParityTests + enum-raw-values.golden.json.
//
// HONESTY / robustness: each enum carries the SAME defensive decode as its Swift counterpart —
// unknown/null sinks to `.other` (`fromRaw`) for the catalogs with an `.other` sink, or to `null`
// (`fromRawOrNull`) for the optional ones. A corrupt stored raw never throws (ASVS V5).
package com.endoapp.insights

/** The endo-specific symptom catalog (mirrors app `SymptomType`, raw values verbatim). */
enum class SymptomType(val raw: String) {
    PELVIC_PAIN("pelvicPain"),
    DYSMENORRHEA("dysmenorrhea"),
    DYSPAREUNIA("dyspareunia"),
    GI_ENDO_BELLY("giEndoBelly"),
    URINARY("urinary"),
    FATIGUE("fatigue"),
    BRAIN_FOG("brainFog"),
    LOW_MOOD("lowMood"),
    HEADACHE("headache"),
    BACK_LEG_PAIN("backLegPain"),
    OTHER("other");

    /** Human label for UI surfaces, in the current [InsightLanguage]. Mirrors the Swift
     *  `SymptomType.displayName` verbatim (both languages). Computed on every read: never cache it across
     *  a language change. */
    val displayName: String
        get() = when (this) {
            PELVIC_PAIN -> loc("Pelvic / abdominal pain", "Unterleibs- / Bauchschmerzen")
            DYSMENORRHEA -> loc("Pain during bleeding", "Schmerzen während der Blutung")
            DYSPAREUNIA -> loc("Pain during intimacy", "Schmerzen bei Intimität")
            GI_ENDO_BELLY -> loc("Bloating / nausea / gut", "Blähbauch / Übelkeit / Darm")
            URINARY -> loc("Urinary discomfort", "Beschwerden beim Wasserlassen")
            FATIGUE -> loc("Fatigue", "Erschöpfung")
            BRAIN_FOG -> loc("Brain fog", "Gehirnnebel")
            LOW_MOOD -> loc("Low mood", "Gedrückte Stimmung")
            HEADACHE -> loc("Headache", "Kopfschmerzen")
            BACK_LEG_PAIN -> loc("Back / leg pain", "Rücken- / Beinschmerzen")
            OTHER -> loc("Something else", "Etwas anderes")
        }

    companion object {
        /** Defensive decode: an unknown or `null` raw maps to `OTHER` (the free-text sink), never throws. */
        fun fromRaw(raw: String?): SymptomType =
            entries.firstOrNull { it.raw == raw } ?: OTHER
    }
}

/** The curated named body-map regions (mirrors app `BodyRegion`, raw values verbatim). */
enum class BodyRegion(val raw: String) {
    LOWER_ABDOMEN_PELVIS("lowerAbdomenPelvis"),
    LOWER_QUADRANT_LEFT("lowerQuadrantLeft"),
    LOWER_QUADRANT_RIGHT("lowerQuadrantRight"),
    LOWER_BACK("lowerBack"),
    HIPS("hips"),
    UPPER_THIGHS("upperThighs"),
    RECTAL_BOWEL("rectalBowel"),
    BLADDER("bladder"),
    CHEST_DIAPHRAGM("chestDiaphragm"),
    SHOULDER("shoulder"),

    // Finer-grained areas (iOS quick 261212-dar). APPENDED, never reordered: the raw value is what is
    // persisted (Room `regionRaw`), exported, and drift-guarded against the Swift case list.
    HEAD("head"),
    NECK("neck"),
    SHOULDER_LEFT("shoulderLeft"),
    SHOULDER_RIGHT("shoulderRight"),
    UPPER_BACK("upperBack"),
    MID_BACK("midBack"),
    RIBS_LEFT("ribsLeft"),
    RIBS_RIGHT("ribsRight"),
    UPPER_ABDOMEN("upperAbdomen"),
    MID_ABDOMEN("midAbdomen"),
    FLANK_LEFT("flankLeft"),
    FLANK_RIGHT("flankRight"),
    GROIN_LEFT("groinLeft"),
    GROIN_RIGHT("groinRight"),
    PELVIC_FLOOR("pelvicFloor"),
    SACRUM_TAILBONE("sacrumTailbone"),
    HIP_LEFT("hipLeft"),
    HIP_RIGHT("hipRight"),
    BUTTOCK_LEFT("buttockLeft"),
    BUTTOCK_RIGHT("buttockRight"),
    THIGH_LEFT("thighLeft"),
    THIGH_RIGHT("thighRight"),
    BACK_THIGH_LEFT("backThighLeft"),
    BACK_THIGH_RIGHT("backThighRight"),
    LOWER_LEG_LEFT("lowerLegLeft"),
    LOWER_LEG_RIGHT("lowerLegRight");

    /** Human label for UI surfaces, in the current [InsightLanguage]. Mirrors the Swift
     *  `BodyRegion.displayName` verbatim (both languages). Computed on every read: never cache it across a
     *  language change. */
    val displayName: String
        get() = when (this) {
            LOWER_ABDOMEN_PELVIS -> loc("Lower abdomen / pelvis", "Unterbauch / Becken")
            LOWER_QUADRANT_LEFT -> loc("Lower left side", "Linker Unterbauch")
            LOWER_QUADRANT_RIGHT -> loc("Lower right side", "Rechter Unterbauch")
            LOWER_BACK -> loc("Lower back", "Unterer Rücken")
            HIPS -> loc("Hips", "Hüften")
            UPPER_THIGHS -> loc("Upper thighs", "Oberschenkel")
            RECTAL_BOWEL -> loc("Rectal / bowel", "Enddarm / Darm")
            BLADDER -> loc("Bladder", "Blase")
            CHEST_DIAPHRAGM -> loc("Chest / diaphragm", "Brustkorb / Zwerchfell")
            SHOULDER -> loc("Shoulder", "Schulter")
            HEAD -> loc("Head", "Kopf")
            NECK -> loc("Neck", "Nacken")
            SHOULDER_LEFT -> loc("Left shoulder", "Linke Schulter")
            SHOULDER_RIGHT -> loc("Right shoulder", "Rechte Schulter")
            UPPER_BACK -> loc("Upper back", "Oberer Rücken")
            MID_BACK -> loc("Mid back", "Mittlerer Rücken")
            RIBS_LEFT -> loc("Left ribs", "Linke Rippen")
            RIBS_RIGHT -> loc("Right ribs", "Rechte Rippen")
            UPPER_ABDOMEN -> loc("Upper abdomen / stomach", "Oberbauch / Magen")
            MID_ABDOMEN -> loc("Around the navel", "Rund um den Nabel")
            FLANK_LEFT -> loc("Left flank", "Linke Flanke")
            FLANK_RIGHT -> loc("Right flank", "Rechte Flanke")
            GROIN_LEFT -> loc("Left groin", "Linke Leiste")
            GROIN_RIGHT -> loc("Right groin", "Rechte Leiste")
            PELVIC_FLOOR -> loc("Pelvic floor / genital area", "Beckenboden / Intimbereich")
            SACRUM_TAILBONE -> loc("Sacrum / tailbone", "Kreuzbein / Steißbein")
            HIP_LEFT -> loc("Left hip", "Linke Hüfte")
            HIP_RIGHT -> loc("Right hip", "Rechte Hüfte")
            BUTTOCK_LEFT -> loc("Left buttock", "Linke Gesäßhälfte")
            BUTTOCK_RIGHT -> loc("Right buttock", "Rechte Gesäßhälfte")
            THIGH_LEFT -> loc("Left thigh (front)", "Linker Oberschenkel (vorn)")
            THIGH_RIGHT -> loc("Right thigh (front)", "Rechter Oberschenkel (vorn)")
            BACK_THIGH_LEFT -> loc("Left thigh (back)", "Linker Oberschenkel (hinten)")
            BACK_THIGH_RIGHT -> loc("Right thigh (back)", "Rechter Oberschenkel (hinten)")
            LOWER_LEG_LEFT -> loc("Left lower leg", "Linker Unterschenkel")
            LOWER_LEG_RIGHT -> loc("Right lower leg", "Rechter Unterschenkel")
        }

    companion object {
        /** Defensive decode: an unknown or `null` raw returns `null` (caller: "not marked"), never throws. */
        fun fromRawOrNull(raw: String?): BodyRegion? =
            raw?.let { r -> entries.firstOrNull { it.raw == r } }
    }
}

/** Bleeding/flow intensity (mirrors app `FlowIntensity`, raw values verbatim). */
enum class FlowIntensity(val raw: String) {
    SPOTTING("spotting"),
    LIGHT("light"),
    MEDIUM("medium"),
    HEAVY("heavy");

    companion object {
        /** Defensive decode: an unknown or `null` raw returns `null`, never throws. */
        fun fromRawOrNull(raw: String?): FlowIntensity? =
            raw?.let { r -> entries.firstOrNull { it.raw == r } }
    }
}

/** The curated food/drink category tags (mirrors app `FoodTag`, raw values verbatim). */
enum class FoodTag(val raw: String) {
    DAIRY("dairy"),
    GLUTEN_WHEAT("glutenWheat"),
    CAFFEINE("caffeine"),
    ALCOHOL("alcohol"),
    HIGH_SUGAR("highSugar"),
    HIGH_FODMAP("highFODMAP"),
    RED_PROCESSED_MEAT("redProcessedMeat"),
    LARGE_MEAL("largeMeal"),
    OTHER("other");

    companion object {
        /** Defensive decode: an unknown or `null` raw maps to `OTHER` (the free-text sink), never throws. */
        fun fromRaw(raw: String?): FoodTag =
            entries.firstOrNull { it.raw == raw } ?: OTHER
    }
}

/** The curated activity types (mirrors app `ActivityType`, raw values verbatim). */
enum class ActivityType(val raw: String) {
    WALKING("walking"),
    CARDIO("cardio"),
    STRENGTH("strength"),
    YOGA_STRETCHING("yogaStretching"),
    OTHER("other"),

    /** Climbing / bouldering (iOS quick 261212-dar). Appended AFTER `OTHER` so the declaration order of
     *  the 1.0 cases, which the parity test pins, is untouched. Pickers show `OTHER` last regardless. */
    CLIMBING("climbing"),

    // More sports (iOS quick 261212-spo). Appended in the Swift declaration order; the golden file
    // mirrors it. The order the pickers show lives app-side (`ActivityType.pickerOrder`).
    RUNNING("running"),
    CYCLING("cycling"),
    SWIMMING("swimming"),
    HIKING("hiking"),
    PILATES("pilates"),
    PELVIC_FLOOR("pelvicFloor"),
    DANCING("dancing"),
    TEAM_SPORTS("teamSports"),
    RACKET_SPORTS("racketSports"),
    MARTIAL_ARTS("martialArts"),
    HORSE_RIDING("horseRiding"),
    WINTER_SPORTS("winterSports"),
    WATER_SPORTS("waterSports");

    companion object {
        /** Defensive decode: an unknown or `null` raw maps to `OTHER` (the free-text sink), never throws. */
        fun fromRaw(raw: String?): ActivityType =
            entries.firstOrNull { it.raw == raw } ?: OTHER
    }
}

/** Perceived activity intensity (mirrors app `ActivityIntensity`, raw values verbatim). */
enum class ActivityIntensity(val raw: String) {
    LOW("low"),
    MEDIUM("medium"),
    HIGH("high");

    companion object {
        /** Defensive decode: an unknown or `null` raw returns `null`, never throws. */
        fun fromRawOrNull(raw: String?): ActivityIntensity? =
            raw?.let { r -> entries.firstOrNull { it.raw == r } }
    }
}

/** Subjective sleep quality (mirrors app `SleepQuality`, raw values verbatim). */
enum class SleepQuality(val raw: String) {
    POOR("poor"),
    OKAY("okay"),
    GOOD("good");

    companion object {
        /** Defensive decode: an unknown or `null` raw returns `null`, never throws. */
        fun fromRawOrNull(raw: String?): SleepQuality? =
            raw?.let { r -> entries.firstOrNull { it.raw == r } }
    }
}
