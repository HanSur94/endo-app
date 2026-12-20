package com.endoapp.app.data

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.data.entities.BleedingEvent
import com.endoapp.app.data.entities.FactorReading
import com.endoapp.app.data.entities.Medication
import com.endoapp.app.data.entities.SymptomReading
import com.endoapp.app.data.entities.TreatmentState
import com.endoapp.app.insights.InsightFingerprint
import com.endoapp.insights.InsightsContext
import com.endoapp.insights.InsightsEngine
import com.endoapp.insights.SuppressionPeriod
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/**
 * What the app hands the insights engine besides the day snapshots (issues #28 and #30), on a real
 * in-memory Room database.
 *
 *  - Suppression is per PERIOD: the history of the Settings switch (append-only `TreatmentState` rows)
 *    becomes periods, a day is stamped with the mode that applied on that day, and today's setting is no
 *    longer stamped on all history.
 *  - Saved medication names reach the engine, so the per-medication card shows the real name.
 *  - Both are part of the insights cache key.
 *
 * All rows are synthetic.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class RepositoryInsightsContextTest {

    private lateinit var db: EndoDatabase
    private val utc: ZoneId = ZoneId.of("UTC")

    private class GrantedConsent : ConsentStore {
        override val state: StateFlow<ConsentState> = MutableStateFlow(ConsentState.Consented(0L))
        override suspend fun grant() = Unit
        override suspend fun withdraw() = Unit
    }

    private fun repo(): EndoRepository = EndoRepository.from(GrantedConsent(), db)

    private fun day(iso: String): LocalDate = LocalDate.parse(iso)
    private fun noonUtcMillis(iso: String): Long = day(iso).atTime(12, 0).atZone(utc).toInstant().toEpochMilli()

    private fun mode(iso: String, mode: String) =
        TreatmentState(id = UUID.randomUUID().toString(), startedAtMillis = noonUtcMillis(iso), modeRaw = mode)

    @Before
    fun setUp() {
        db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), EndoDatabase::class.java).build()
    }

    @After
    fun tearDown() = db.close()

    @Test
    fun noModeChange_meansNeverSuppressed() = runTest {
        assertEquals(emptyList<SuppressionPeriod>(), repo().suppressionPeriods(utc))
        // An explicit empty list, not null: the periods are the source of truth, not the per-day flags.
        assertEquals(emptyList<SuppressionPeriod>(), repo().insightsContext(utc).suppression)
    }

    @Test
    fun switchHistory_becomesPeriods_closedAndOpenEnded() = runTest {
        val repo = repo()
        // Inserted out of order on purpose.
        repo.upsertTreatment(mode("2026-03-01", "naturallyCycling"))
        repo.upsertTreatment(mode("2026-02-01", "suppressed"))
        repo.upsertTreatment(mode("2026-06-10", "suppressed"))
        assertEquals(
            listOf(
                SuppressionPeriod(day("2026-02-01"), day("2026-02-28")), // the day before natural cycling resumed
                SuppressionPeriod(day("2026-06-10"), null),              // still going on
            ),
            repo.suppressionPeriods(utc),
        )
    }

    @Test
    fun twoChangesOnOneDay_theLaterOneDecides() = runTest {
        val repo = repo()
        val morning = day("2026-04-05").atTime(8, 0).atZone(utc).toInstant().toEpochMilli()
        val evening = day("2026-04-05").atTime(20, 0).atZone(utc).toInstant().toEpochMilli()
        repo.upsertTreatment(TreatmentState("b", evening, "naturallyCycling"))
        repo.upsertTreatment(TreatmentState("a", morning, "suppressed"))
        assertEquals("switched on and off again the same day: no period", emptyList<SuppressionPeriod>(), repo.suppressionPeriods(utc))
    }

    @Test
    fun aDayIsStampedWithTheModeOfThatDay_notWithTodaysSetting() = runTest {
        val previous = java.util.TimeZone.getDefault()
        java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("UTC"))
        try {
            val repo = repo()
            for (iso in listOf("2026-01-20", "2026-02-10", "2026-03-15")) {
                repo.upsertBleeding(BleedingEvent(id = "b-$iso", epochDay = day(iso).toEpochDay(), flowRaw = "medium"))
            }
            repo.upsertTreatment(mode("2026-02-01", "suppressed"))
            repo.upsertTreatment(mode("2026-03-01", "naturallyCycling"))

            val byDay = repo.daySnapshots().associate { it.day to it.suppressed }
            assertEquals(
                mapOf(day("2026-01-20") to false, day("2026-02-10") to true, day("2026-03-15") to false),
                byDay,
            )

            // Switching cycle tracking off TODAY suppresses from today on. Earlier days keep their mode.
            repo.upsertTreatment(mode("2026-06-01", "suppressed"))
            val after = repo.daySnapshots().associate { it.day to it.suppressed }
            assertEquals(byDay, after)
        } finally {
            java.util.TimeZone.setDefault(previous)
        }
    }

    @Test
    fun medicationNames_reachTheContext_archivedOnesToo_blankOnesNot() = runTest {
        val repo = repo()
        val a = UUID.randomUUID(); val b = UUID.randomUUID(); val c = UUID.randomUUID()
        repo.upsertMedication(Medication(id = a.toString(), name = "  Demo tablet A ", createdAtMillis = 1))
        repo.upsertMedication(Medication(id = b.toString(), name = "Demo tablet B", createdAtMillis = 2, isArchived = true))
        repo.upsertMedication(Medication(id = c.toString(), name = "   ", createdAtMillis = 3))
        repo.upsertMedication(Medication(id = "not-a-uuid", name = "Odd id", createdAtMillis = 4))
        assertEquals(
            mapOf(a to "Demo tablet A", b to "Demo tablet B"),
            repo.insightsContext(utc).medicationNames,
        )
    }

    @Test
    fun theMedicationCardCarriesTheSavedName() = runTest {
        val previous = java.util.TimeZone.getDefault()
        java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("UTC"))
        try {
            val repo = repo()
            val med = UUID.randomUUID()
            repo.upsertMedication(Medication(id = med.toString(), name = "Demo tablet A", createdAtMillis = 1))
            val today = day("2026-06-30")
            // 60 logged days; the medication is taken on the last 30, and pelvic pain is lower then.
            for (i in 0 until 60) {
                val d = today.minusDays((59 - i).toLong())
                val onMedication = i >= 30
                repo.upsertSymptom(
                    SymptomReading(id = "s$i", epochDay = d.toEpochDay(), typeRaw = "pelvicPain", severity = if (onMedication) 3 + i % 2 else 6 + i % 2),
                )
                if (onMedication) {
                    repo.upsertFactor(FactorReading(id = "m$i", epochDay = d.toEpochDay(), kindRaw = "medication", valueRaw = med.toString()))
                }
            }
            val key = "medication.$med.beforeAfter"
            val named = InsightsEngine.insights(repo.daySnapshots(), today, emptySet(), repo.insightsContext())
                .firstOrNull { it.signalKey == key }
            assertTrue("the scenario must produce the per-medication card", named != null)
            assertTrue("the card names the medication: ${named!!.headline} | ${named.detail}", (named.headline + named.detail).contains("Demo tablet A"))

            val unnamed = InsightsEngine.insights(repo.daySnapshots(), today, emptySet(), InsightsContext())
                .first { it.signalKey == key }
            assertTrue("without the names the engine numbers it", (unnamed.headline + unnamed.detail).contains("Medication 1"))
        } finally {
            java.util.TimeZone.setDefault(previous)
        }
    }

    @Test
    fun contextIsPartOfTheCacheKey() = runTest {
        val repo = repo()
        val med = UUID.randomUUID()
        repo.upsertMedication(Medication(id = med.toString(), name = "Demo tablet A", createdAtMillis = 1))
        val snapshots = repo.daySnapshots()
        val before = InsightFingerprint.make(snapshots, emptySet(), repo.insightsContext(utc), "en")

        repo.upsertMedication(Medication(id = med.toString(), name = "Demo tablet B", createdAtMillis = 1))
        val renamed = InsightFingerprint.make(snapshots, emptySet(), repo.insightsContext(utc), "en")
        assertNotEquals("renaming a medication recomputes", before, renamed)

        repo.upsertTreatment(mode("2026-02-01", "suppressed"))
        val switched = InsightFingerprint.make(snapshots, emptySet(), repo.insightsContext(utc), "en")
        assertNotEquals("switching cycle tracking off recomputes", renamed, switched)

        assertNotEquals("a language change recomputes", switched, InsightFingerprint.make(snapshots, emptySet(), repo.insightsContext(utc), "de"))
        assertEquals("the key is stable", switched, InsightFingerprint.make(snapshots, emptySet(), repo.insightsContext(utc), "en"))
    }
}
