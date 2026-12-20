package com.endoapp.app.wellbeing

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.preferencesDataStoreFile
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The three display preferences of the Home extras: defaults, round trip, and where they live. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class WellbeingSettingsTest {

    private val context = ApplicationProvider.getApplicationContext<android.content.Context>()
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    private fun settings() = WellbeingSettings(
        PreferenceDataStoreFactory.create(scope = scope) { context.preferencesDataStoreFile("wellbeing_test_${System.nanoTime()}") },
    )

    @After
    fun tearDown() = scope.cancel()

    @Test
    fun defaults_starterNothingSeenAffirmationShown() = runBlocking {
        assertEquals(WellbeingPrefs(selectedAvatarRaw = null, seenUnlockedCount = 1, affirmationsEnabled = true), settings().prefs.first())
    }

    @Test
    fun roundTrip() = runBlocking {
        val s = settings()
        s.selectAvatar("cow")
        s.setAffirmationsEnabled(false)
        s.markSeen(4)
        assertEquals(WellbeingPrefs("cow", 4, false), s.prefs.first())
    }

    /** A deleted day can lower the number of unlocked companions; "seen" must not count down with it,
     *  or the same companion would be announced as new a second time. */
    @Test
    fun seenCount_neverGoesDown() = runBlocking {
        val s = settings()
        s.markSeen(6)
        s.markSeen(3)
        assertEquals(6, s.prefs.first().seenUnlockedCount)
    }

    /** Display preferences are kept apart from the health database and from the reminder file. */
    @Test
    fun ownFile() {
        assertEquals("wellbeing", WellbeingSettings.FILE_NAME)
        assertNotEquals(com.endoapp.app.reminders.ReminderSettings.FILE_NAME, WellbeingSettings.FILE_NAME)
    }
}
