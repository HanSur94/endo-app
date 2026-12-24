package com.endoapp.app.terminology

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.preferencesDataStoreFile
import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.reminders.ReminderSettings
import com.endoapp.app.wellbeing.WellbeingSettings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** How the app refers to things: neutral defaults, round trip, the text limit, and where it is stored. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class TerminologySettingsTest {

    private val context = ApplicationProvider.getApplicationContext<android.content.Context>()
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    private fun settings() = TerminologySettings(
        PreferenceDataStoreFactory.create(scope = scope) { context.preferencesDataStoreFile("terminology_test_${System.nanoTime()}") },
    )

    @After
    fun tearDown() = scope.cancel()

    @Test
    fun defaultsAreNeutral() = runBlocking {
        assertEquals(Terminology(BleedingTerm.BLEEDING, pronouns = null, displayName = null), settings().prefs.first())
    }

    @Test
    fun roundTrip_andBlankIsNotSet() = runBlocking {
        val s = settings()
        s.setBleedingTerm(BleedingTerm.PERIOD)
        s.setPronouns("they/them")
        s.setDisplayName("Kim")
        assertEquals(Terminology(BleedingTerm.PERIOD, "they/them", "Kim"), s.prefs.first())
        s.setPronouns("  ")
        s.setDisplayName("")
        assertEquals(Terminology(BleedingTerm.PERIOD), s.prefs.first())
    }

    @Test
    fun textIsLimited_andAnEmojiAtTheLimitStaysWhole() = runBlocking {
        val s = settings()
        s.setDisplayName("a".repeat(200))
        assertEquals("a".repeat(60), s.prefs.first().displayName)
        assertEquals("a".repeat(59) + "🌸", TerminologySettings.bounded("a".repeat(59) + "🌸🌸"))
    }

    /** The raws are the Swift case names; an unknown one falls back to the neutral word. */
    @Test
    fun raws() {
        assertEquals(listOf("bleeding", "period", "menstruation"), BleedingTerm.entries.map { it.raw })
        assertEquals(BleedingTerm.BLEEDING, BleedingTerm.fromRaw("something new"))
        assertEquals(BleedingTerm.BLEEDING, BleedingTerm.fromRaw(null))
    }

    @Test
    fun ownFile() {
        assertEquals("terminology", TerminologySettings.FILE_NAME)
        assertEquals(3, setOf(TerminologySettings.FILE_NAME, WellbeingSettings.FILE_NAME, ReminderSettings.FILE_NAME).size)
    }
}
