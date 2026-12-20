// EndoInsights (:insights) — the three-state factor model the CorrelationEngine binarizes a day into.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/Factor.swift`. Pure-JVM. Swift's
// `enum Factor` with associated values becomes a Kotlin `sealed interface` (payload-free cases are
// `data object`, payloaded cases are `data class` — structural equality mirrors Swift `Equatable`).
//
// THE CORE HONESTY INVARIANT: every factor is exactly one of three states on a day —
// `PRESENT` / `ABSENT` / `UNOBSERVED`. `UNOBSERVED` is EXCLUDED from BOTH the present and absent groups
// (a null severity/stress/mood/sleepQuality is "not logged", NEVER a 0). The engine never coerces a
// missing signal to a value; it drops the day from that factor's denominator.
package com.endoapp.insights

/** A day's state for a given factor. `UNOBSERVED` is excluded from both groups (absence ≠ 0). */
internal enum class FactorState {
    PRESENT,
    ABSENT,
    UNOBSERVED,
}

/** A bounded factor a symptom/bleeding target can be correlated against. The payload cases carry the
 *  parametric families (food tag, activity type, cycle phase) so enumeration stays exhaustive and
 *  deterministic. Each case maps to a stable `key` — the `signalKey` fragment the Insight is built on. */
internal sealed interface Factor {
    /** The stable `signalKey` fragment for this factor. Sortable for determinism. */
    val key: String

    /** A human-readable label for the (hand-written, non-causal) Insight copy. */
    val displayLabel: String

    data class Food(val tag: FoodTag) : Factor {
        override val key: String get() = "food.${tag.raw}"
        override val displayLabel: String get() = foodLabel(tag)
    }

    data object ActivityPresent : Factor {
        override val key: String get() = "activity.present"
        override val displayLabel: String get() = loc("activity", "Aktivität")
    }

    data class Activity(val type: ActivityType) : Factor {
        override val key: String get() = "activity.${type.raw}"
        override val displayLabel: String get() = activityLabel(type)
    }

    data object SleepPoor : Factor {
        override val key: String get() = "sleep.poor"
        override val displayLabel: String get() = loc("poor sleep", "Schlechter Schlaf")
    }

    data object StressHigh : Factor {
        override val key: String get() = "stress.high"
        override val displayLabel: String get() = loc("high stress", "Hoher Stress")
    }

    data object MoodLow : Factor {
        override val key: String get() = "mood.low"
        override val displayLabel: String get() = loc("low mood", "Gedrückte Stimmung")
    }

    data object MedicationTaken : Factor {
        override val key: String get() = "medication.taken"
        override val displayLabel: String get() = loc("medication", "Medikament")
    }

    data object PrnTaken : Factor {
        override val key: String get() = "prn.taken"
        override val displayLabel: String get() = loc("as-needed pain relief", "Schmerzmittel bei Bedarf")
    }

    data class CyclePhaseFactor(val phase: CyclePhase) : Factor {
        override val key: String get() = "cyclePhase.${phase.raw}"
        override val displayLabel: String get() = loc("${phaseLabel(phase)} phase", phaseLabel(phase))
    }

    companion object {
        // MARK: - Named threshold constants — the ONLY judgement calls. Ported VERBATIM (do NOT re-derive).

        /** High-stress present when `stress >= 7` on the 0…10 scale (top ~third). */
        const val highStressThreshold: Int = 7

        /** Low-mood present when `mood <= 2` on the 1…5 valence scale (bottom two). */
        const val lowMoodThreshold: Int = 2

        /** Each correlation group (present/absent, W/O) needs at least this many observations before the
         *  engine will test the pair (mirrors `TrendsEngine.minLoggedDays`). */
        const val perGroupMinimum: Int = 3

        // MARK: - Three-state binarization (nil is NEVER coerced to 0).

        /** The factor's state on a day.
         *
         *  ABSENT NEEDS EVIDENCE (GitHub issue #27). A factor used to count as absent on any day with any
         *  log at all. A day on which the user only ticked a symptom then counted as "no dairy", and days
         *  of thorough logging carried both more tags and more symptoms: an association made by logging
         *  effort. Now a factor is `ABSENT` only when its own part of the log was used that day:
         *    - a food tag: some OTHER food tag was logged (the food list was filled in);
         *    - activity / a specific activity: a different activity was logged, or no activity but at
         *      least one other lifestyle entry (food, sleep, stress, mood, medication);
         *    - medication / as-needed pain relief: not logged, but another lifestyle entry was;
         *    - sleep, stress, mood: unchanged — they were always judged on their own reading only.
         *  Everything else is `UNOBSERVED` and leaves both groups (absence ≠ 0). */
        fun stateOf(factor: Factor, day: DaySnapshot): FactorState = when (factor) {
            is Food -> {
                if (day.foodTags.contains(factor.tag)) FactorState.PRESENT
                else if (day.foodTags.isEmpty()) FactorState.UNOBSERVED else FactorState.ABSENT
            }

            is ActivityPresent -> {
                if (day.activityType != null) FactorState.PRESENT
                else if (lifestyleLogged(day)) FactorState.ABSENT else FactorState.UNOBSERVED
            }

            is Activity -> {
                if (day.activityType == factor.type) FactorState.PRESENT
                else if (day.activityType != null) FactorState.ABSENT // a different activity logged → absent
                else if (lifestyleLogged(day)) FactorState.ABSENT else FactorState.UNOBSERVED
            }

            is SleepPoor -> {
                val quality = day.sleepQuality
                if (quality == null) FactorState.UNOBSERVED // null sleep → unobserved
                else if (quality == SleepQuality.POOR) FactorState.PRESENT else FactorState.ABSENT
            }

            is StressHigh -> {
                val stress = day.stress
                if (stress == null) FactorState.UNOBSERVED // null stress → unobserved
                else if (stress >= highStressThreshold) FactorState.PRESENT else FactorState.ABSENT
            }

            is MoodLow -> {
                val mood = day.mood
                if (mood == null) FactorState.UNOBSERVED // null mood → unobserved
                else if (mood <= lowMoodThreshold) FactorState.PRESENT else FactorState.ABSENT
            }

            is MedicationTaken -> {
                if (day.medicationsTaken.isNotEmpty()) FactorState.PRESENT
                else if (lifestyleLogged(day)) FactorState.ABSENT else FactorState.UNOBSERVED
            }

            is PrnTaken -> {
                if (day.tookPRN) FactorState.PRESENT
                else if (lifestyleLogged(day)) FactorState.ABSENT else FactorState.UNOBSERVED
            }

            is CyclePhaseFactor -> {
                // Cannot be evaluated without the engine-supplied label; the engine calls the phase overload.
                FactorState.UNOBSERVED
            }
        }

        /** True if the day carries at least one LIFESTYLE entry: food, activity, sleep, medication,
         *  as-needed pain relief, stress or mood. Symptoms, pain, bleeding and notes do not count: they say
         *  nothing about whether the lifestyle part of the day was filled in. */
        fun lifestyleLogged(day: DaySnapshot): Boolean =
            day.foodTags.isNotEmpty() ||
                day.activityType != null ||
                day.activityMinutes != null ||
                day.activityIntensity != null ||
                day.sleepHours != null ||
                day.sleepQuality != null ||
                day.medicationsTaken.isNotEmpty() ||
                day.tookPRN ||
                day.stress != null ||
                day.mood != null

        /** Cycle-phase-aware state. `phase` is the engine-supplied `CyclePhaseMapper` label for this day (or
         *  null if the day is outside any estimated window / the user is suppressed → no windows). For a
         *  `CyclePhaseFactor(target)`: `PRESENT` iff `phase == target`, `ABSENT` iff the day is labelled a
         *  DIFFERENT phase, `UNOBSERVED` iff the day has no phase label. Non-phase factors delegate. */
        fun stateOf(factor: Factor, day: DaySnapshot, phase: CyclePhase?): FactorState {
            if (factor !is CyclePhaseFactor) return stateOf(factor, day)
            if (phase == null) return FactorState.UNOBSERVED // no window label → unobserved (suppressed)
            return if (phase == factor.phase) FactorState.PRESENT else FactorState.ABSENT
        }

        // MARK: - "Day has any log".

        /** True if the day carries ANY logged signal. No longer decides absent-vs-unobserved (issue #27:
         *  see [stateOf]); kept for callers that ask whether a day exists in the stream. */
        fun hasAnyLog(day: DaySnapshot): Boolean =
            day.symptoms.isNotEmpty() ||
                day.pain.isNotEmpty() ||
                day.flow != null ||
                day.clots ||
                day.foodTags.isNotEmpty() ||
                day.activityType != null ||
                day.activityMinutes != null ||
                day.activityIntensity != null ||
                day.sleepHours != null ||
                day.sleepQuality != null ||
                day.medicationsTaken.isNotEmpty() ||
                day.tookPRN ||
                day.stress != null ||
                day.mood != null ||
                day.hasNote
    }
}

// MARK: - Labels (package-local; mirrors CyclePhaseMapper.displayName / phaseName).

private fun foodLabel(tag: FoodTag): String = when (tag) {
    FoodTag.DAIRY -> loc("dairy", "Milchprodukte")
    FoodTag.GLUTEN_WHEAT -> loc("gluten / wheat", "Gluten / Weizen")
    FoodTag.CAFFEINE -> loc("caffeine", "Koffein")
    FoodTag.ALCOHOL -> loc("alcohol", "Alkohol")
    FoodTag.HIGH_SUGAR -> loc("high-sugar food", "Zuckerreiches Essen")
    FoodTag.HIGH_FODMAP -> loc("high-FODMAP food", "FODMAP-reiches Essen")
    FoodTag.RED_PROCESSED_MEAT -> loc("red / processed meat", "Rotes / verarbeitetes Fleisch")
    FoodTag.LARGE_MEAL -> loc("a large meal", "Große Mahlzeit")
    FoodTag.OTHER -> loc("other food", "Anderes Essen")
}

private fun activityLabel(type: ActivityType): String = when (type) {
    ActivityType.WALKING -> loc("walking", "Gehen")
    ActivityType.CARDIO -> loc("cardio", "Cardio")
    ActivityType.STRENGTH -> loc("strength training", "Krafttraining")
    ActivityType.YOGA_STRETCHING -> loc("yoga / stretching", "Yoga / Dehnen")
    ActivityType.OTHER -> loc("other activity", "Andere Aktivität")
    ActivityType.CLIMBING -> loc("climbing", "Klettern")
    ActivityType.RUNNING -> loc("running", "Laufen")
    ActivityType.CYCLING -> loc("cycling", "Radfahren")
    ActivityType.SWIMMING -> loc("swimming", "Schwimmen")
    ActivityType.HIKING -> loc("hiking", "Wandern")
    ActivityType.PILATES -> loc("pilates", "Pilates")
    ActivityType.PELVIC_FLOOR -> loc("pelvic floor exercises", "Beckenbodenübungen")
    ActivityType.DANCING -> loc("dancing", "Tanzen")
    ActivityType.TEAM_SPORTS -> loc("team sports", "Mannschaftssport")
    ActivityType.RACKET_SPORTS -> loc("racket sports", "Schlägersport")
    ActivityType.MARTIAL_ARTS -> loc("martial arts", "Kampfsport")
    ActivityType.HORSE_RIDING -> loc("horse riding", "Reiten")
    ActivityType.WINTER_SPORTS -> loc("skiing / snowboarding", "Skifahren / Snowboarden")
    ActivityType.WATER_SPORTS -> loc("rowing / paddling", "Rudern / Paddeln")
}

private fun phaseLabel(phase: CyclePhase): String = when (phase) {
    CyclePhase.MENSTRUAL -> loc("menstrual", "Menstruationsphase")
    CyclePhase.FOLLICULAR -> loc("follicular", "Follikelphase")
    CyclePhase.OVULATORY -> loc("ovulatory", "Ovulationsphase")
    CyclePhase.LUTEAL -> loc("luteal", "Lutealphase")
}
