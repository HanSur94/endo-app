// EndoApp (:app) — how the app refers to things: the word for bleeding, and an optional pronoun and
// display name. Kotlin port of the iOS `TerminologyPreference` / `TerminologyStore`.
//
// Device-local, in its OWN Preferences DataStore file (iOS keeps it in `UserDefaults`): not health data,
// not part of the export file, untouched by consent withdrawal. A name is personal, so unlike the other
// preference files this one is left out of the Android backup (`res/xml/data_extraction_rules.xml`,
// `res/xml/full_backup_content.xml`; pinned by `BackupRulesTest`).
package com.endoapp.app.terminology

import androidx.compose.runtime.staticCompositionLocalOf
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/** The word the app uses for bleeding. The raws equal the Swift case names. The words are in `TerminologyCopy`. */
enum class BleedingTerm(val raw: String) {
    BLEEDING("bleeding"),
    PERIOD("period"),
    MENSTRUATION("menstruation");

    companion object {
        /** An unknown or missing raw is the neutral default. */
        fun fromRaw(raw: String?): BleedingTerm = entries.firstOrNull { it.raw == raw } ?: BLEEDING
    }
}

/** The preferences as plain values. Neutral defaults; everything is optional. */
data class Terminology(
    val bleedingTerm: BleedingTerm = BleedingTerm.BLEEDING,
    /** `null` = not set; the app assumes nothing. */
    val pronouns: String? = null,
    val displayName: String? = null,
)

/** The person's choice, for every screen below `AppGate`. The neutral default where nothing provides it. */
val LocalTerminology = staticCompositionLocalOf { Terminology() }

class TerminologySettings(private val dataStore: DataStore<Preferences>) {

    val prefs: Flow<Terminology> = dataStore.data.map { p ->
        Terminology(
            bleedingTerm = BleedingTerm.fromRaw(p[KEY_BLEEDING]),
            pronouns = p[KEY_PRONOUNS],
            displayName = p[KEY_NAME],
        )
    }

    suspend fun setBleedingTerm(term: BleedingTerm) {
        dataStore.edit { it[KEY_BLEEDING] = term.raw }
    }

    suspend fun setPronouns(text: String) = setText(KEY_PRONOUNS, text)

    suspend fun setDisplayName(text: String) = setText(KEY_NAME, text)

    /** Blank text is stored as "not set". */
    private suspend fun setText(key: Preferences.Key<String>, text: String) {
        dataStore.edit { if (text.isBlank()) it.remove(key) else it[key] = bounded(text) }
    }

    companion object {
        const val FILE_NAME: String = "terminology"

        /** The iOS limit for both text fields. */
        const val MAX_TEXT_LENGTH: Int = 60

        /** The first [MAX_TEXT_LENGTH] code points, so an emoji at the limit is never cut in half. */
        fun bounded(text: String): String =
            if (text.codePointCount(0, text.length) <= MAX_TEXT_LENGTH) text
            else text.substring(0, text.offsetByCodePoints(0, MAX_TEXT_LENGTH))

        private val KEY_BLEEDING = stringPreferencesKey("terminology.bleedingTerm")
        private val KEY_PRONOUNS = stringPreferencesKey("terminology.pronouns")
        private val KEY_NAME = stringPreferencesKey("terminology.displayName")
    }
}
