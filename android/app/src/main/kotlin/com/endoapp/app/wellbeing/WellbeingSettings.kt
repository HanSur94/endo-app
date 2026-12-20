// EndoApp (:app) — the three display preferences of the Home extras: the chosen companion, how many
// unlocked companions the person has already seen, and whether the daily affirmation is shown.
//
// Device-local, in their OWN Preferences DataStore file (like the reminder preferences): display
// preferences are not health data, are not part of the export file, and consent withdrawal does not
// touch them. The key names equal the iOS `UserDefaults` keys.
package com.endoapp.app.wellbeing

import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/** A plain-value snapshot of the preferences (no Android types). */
data class WellbeingPrefs(
    /** The chosen companion's raw value, or null when nothing was chosen yet (the starter shows). */
    val selectedAvatarRaw: String? = null,
    /** How many unlocked companions the picker has already shown. Starts at 1 (the starter). */
    val seenUnlockedCount: Int = 1,
    /** Whether Home shows the daily affirmation. Default: shown. */
    val affirmationsEnabled: Boolean = true,
)

class WellbeingSettings(private val dataStore: DataStore<Preferences>) {

    val prefs: Flow<WellbeingPrefs> = dataStore.data.map { p ->
        WellbeingPrefs(
            selectedAvatarRaw = p[KEY_SELECTED],
            seenUnlockedCount = p[KEY_SEEN] ?: 1,
            affirmationsEnabled = p[KEY_AFFIRMATIONS] ?: true,
        )
    }

    suspend fun selectAvatar(raw: String) {
        dataStore.edit { it[KEY_SELECTED] = raw }
    }

    /** Remember that the picker showed [count] unlocked companions. Never counts down. */
    suspend fun markSeen(count: Int) {
        dataStore.edit { it[KEY_SEEN] = maxOf(it[KEY_SEEN] ?: 1, count) }
    }

    suspend fun setAffirmationsEnabled(enabled: Boolean) {
        dataStore.edit { it[KEY_AFFIRMATIONS] = enabled }
    }

    companion object {
        const val FILE_NAME: String = "wellbeing"

        private val KEY_SELECTED = stringPreferencesKey("avatar.selected")
        private val KEY_SEEN = intPreferencesKey("avatar.seenUnlockedCount")
        private val KEY_AFFIRMATIONS = booleanPreferencesKey("affirmations.enabled")
    }
}
