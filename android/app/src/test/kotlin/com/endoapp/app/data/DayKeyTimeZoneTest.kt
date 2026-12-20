package com.endoapp.app.data

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.data.entities.BleedingEvent
import com.endoapp.app.data.entities.DayEntry
import com.endoapp.app.data.entities.SymptomReading
import com.endoapp.app.health.HealthRecordMapping
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.TimeZone

/**
 * Issue #36 on Android: a logged day does NOT move when the time zone changes.
 *
 * iOS stored a day as the instant of local midnight and bucketed it again with the current calendar, so
 * days shifted after travelling west. Android never had that pattern: every day-scoped row is keyed by
 * `epochDay` (`LocalDate.toEpochDay()`, a calendar-day number with no zone in it), the export writes
 * `yyyy-MM-dd`, and the engine works on `LocalDate`. This test proves it on a real database: rows written
 * with the device in Europe/Berlin read back as the same calendar days in America/Los_Angeles and
 * Pacific/Apia, across both daylight-saving changes.
 *
 * The one place an instant becomes a day is the Health Connect import, at import time; the stored row is
 * a calendar day from then on (second test). The scan at the end keeps the pattern out.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DayKeyTimeZoneTest {

    private lateinit var db: EndoDatabase
    private lateinit var savedZone: TimeZone

    private class GrantedConsent : ConsentStore {
        override val state: StateFlow<ConsentState> = MutableStateFlow(ConsentState.Consented(0L))
        override suspend fun grant() = Unit
        override suspend fun withdraw() = Unit
    }

    private fun repo(): EndoRepository = EndoRepository.from(GrantedConsent(), db)

    private fun device(zone: String) = TimeZone.setDefault(TimeZone.getTimeZone(zone))

    /** Days around both 2026 daylight-saving changes in Berlin (29 March, 25 October), a year end and a
     *  leap day. */
    private val days: List<LocalDate> = listOf(
        "2026-03-28", "2026-03-29", "2026-03-30",
        "2026-10-24", "2026-10-25", "2026-10-26",
        "2026-12-31", "2027-01-01", "2028-02-29",
    ).map(LocalDate::parse)

    @Before
    fun setUp() {
        savedZone = TimeZone.getDefault()
        db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), EndoDatabase::class.java).build()
    }

    @After
    fun tearDown() {
        db.close()
        TimeZone.setDefault(savedZone)
    }

    @Test
    fun daysWrittenInBerlin_readBackAsTheSameDays_inLosAngelesAndApia() = runTest {
        device("Europe/Berlin")
        val repo = repo()
        for (d in days) {
            val key = d.toEpochDay()
            repo.upsertDayEntry(DayEntry(id = "e$key", epochDay = key, note = "demo"))
            repo.upsertSymptom(SymptomReading(id = "s$key", epochDay = key, typeRaw = "fatigue", severity = 4))
            repo.upsertBleeding(BleedingEvent(id = "b$key", epochDay = key, flowRaw = "light"))
        }
        val inBerlin = repo.daySnapshots().map { it.day }
        assertEquals(days, inBerlin)

        for (zone in listOf("America/Los_Angeles", "Pacific/Apia", "UTC", "Asia/Kolkata")) {
            device(zone)
            val snapshots = repo.daySnapshots()
            assertEquals("the same calendar days in $zone", days, snapshots.map { it.day })
            assertEquals("no two days merged in $zone", days.size, snapshots.size)
            for (d in days) {
                assertEquals("day rows are found under the same key in $zone", 1, repo.symptomsForDay(d.toEpochDay()).size)
            }
            // A period run stays a run: the three days around each clock change are still neighbours.
            assertEquals(1L, snapshots[1].day.toEpochDay() - snapshots[0].day.toEpochDay())
            assertEquals(1L, snapshots[4].day.toEpochDay() - snapshots[3].day.toEpochDay())
        }
    }

    @Test
    fun exportWritesCalendarDays_theSameInEveryZone() = runTest {
        device("Europe/Berlin")
        val repo = repo()
        for (d in days) repo.upsertBleeding(BleedingEvent(id = "b${d.toEpochDay()}", epochDay = d.toEpochDay(), flowRaw = "light"))
        val berlin = repo.exportSnapshot().bleedingEvents.map { it.day }
        device("America/Los_Angeles")
        val losAngeles = repo.exportSnapshot().bleedingEvents.map { it.day }
        assertEquals(days.map { it.toString() }, berlin)
        assertEquals(berlin, losAngeles)
    }

    @Test
    fun healthImport_decidesTheDayOnce_atImportTime() {
        // 23:30 on 28 March in Berlin is still 28 March there, and 14:30 the same day in Los Angeles.
        val lateEvening = Instant.parse("2026-03-28T22:30:00Z")
        val berlin = HealthRecordMapping.epochDayFor(lateEvening, ZoneId.of("Europe/Berlin"))
        assertEquals(LocalDate.parse("2026-03-28").toEpochDay(), berlin)
        // 00:30 on 29 March in Berlin: the import files it under the 29th. Stored as that number, it is
        // read back as the 29th in any zone (first test); it is not recomputed from the instant.
        val afterMidnight = Instant.parse("2026-03-28T23:30:00Z")
        assertEquals(LocalDate.parse("2026-03-29").toEpochDay(), HealthRecordMapping.epochDayFor(afterMidnight, ZoneId.of("Europe/Berlin")))
        assertEquals(LocalDate.parse("2026-03-28").toEpochDay(), HealthRecordMapping.epochDayFor(afterMidnight, ZoneId.of("America/Los_Angeles")))
    }

    @Test
    fun noDayScopedEntityStoresAnInstantAsItsDay() {
        val root = System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set")
        val entities = File(root, "android/app/src/main/kotlin/com/endoapp/app/data/entities")
            .listFiles { f -> f.extension == "kt" }!!.toList()
        val dayScoped = entities.filter { it.readText().contains(") : DayScoped") }
        assertTrue("expected the six day-scoped entities, saw ${dayScoped.map { it.name }}", dayScoped.size >= 6)
        for (file in dayScoped) {
            val text = file.readText()
            assertTrue("${file.name} must be keyed by epochDay", text.contains("override val epochDay: Long"))
            assertFalse("${file.name} must not key its day by a midnight instant", Regex("""val \w*[dD]ay\w*Millis""").containsMatchIn(text))
        }
    }
}
