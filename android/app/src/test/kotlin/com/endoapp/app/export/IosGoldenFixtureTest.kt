package com.endoapp.app.export

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GitHub issue #31 — one backup file for both platforms.
 *
 * `endo-export-ios-golden-v1.enc` was written ONCE by the iOS codec (`BackupCodec` in the iOS app, test
 * `BackupTests.writeTheIOSGoldenFile`) and committed. This test opens it with the Android codec and maps
 * it to Room entities, so a change on either side that breaks reading the other's files turns red. The
 * counterpart on iOS (`BackupTests.theAndroidGoldenFile_opensOnIOS`) opens the Android golden file.
 *
 * Decode-only: the file is never regenerated here (every encode draws a fresh salt and nonce).
 */
class IosGoldenFixtureTest {

    private val passphrase = "endo-ios-golden-fixture-v1-known-passphrase"

    /** The same values as `BackupTests.iosGoldenEnvelope()` on the iOS side. */
    private fun expected(): ExportEnvelope = ExportEnvelope(
        schemaVersion = 1,
        exportedAt = "2026-12-15T12:00:00.000Z",
        dayEntries = listOf(
            DayEntryDto(id = "1d000000-0000-4000-8000-000000000001", day = "2026-12-01", note = "written on iOS"),
            DayEntryDto(id = "1d000000-0000-4000-8000-000000000002", day = "2026-12-02", note = null),
        ),
        symptomReadings = listOf(
            SymptomReadingDto(id = "1d000000-0000-4000-8000-000000000003", day = "2026-12-01", typeRaw = "pelvicPain", severity = 6),
            SymptomReadingDto(id = "1d000000-0000-4000-8000-000000000004", day = "2026-12-02", typeRaw = "fatigue", severity = null),
        ),
        painPoints = listOf(
            PainPointDto(id = "1d000000-0000-4000-8000-000000000005", day = "2026-12-01", regionRaw = "lowerAbdomen", severity = 4),
        ),
        bleedingEvents = listOf(
            BleedingEventDto(id = "1d000000-0000-4000-8000-000000000006", day = "2026-12-01", flowRaw = "heavy", clots = true),
        ),
        factorReadings = listOf(
            FactorReadingDto(id = "1d000000-0000-4000-8000-000000000007", day = "2026-12-01", kindRaw = "sleep", valueRaw = "good", amount = 7.5),
            FactorReadingDto(id = "1d000000-0000-4000-8000-000000000008", day = "2026-12-01", kindRaw = "stress", level = 0),
            FactorReadingDto(
                id = "1d000000-0000-4000-8000-000000000009", day = "2026-12-01", kindRaw = "medication",
                valueRaw = "1d000000-0000-4000-8000-00000000000a",
            ),
        ),
        medications = listOf(
            MedicationDto(
                id = "1d000000-0000-4000-8000-00000000000a", name = "Ibuprofen", note = "Größe: 400 mg",
                createdAt = "2026-11-01T08:00:00.000Z", isArchived = false,
            ),
        ),
        treatmentStates = listOf(
            TreatmentStateDto(id = "1d000000-0000-4000-8000-00000000000b", startedAt = "2026-11-15T09:30:00.500Z", modeRaw = "suppressed"),
        ),
        importedSamples = listOf(
            ImportedSampleDto(
                id = "1d000000-0000-4000-8000-00000000000c", hcRecordId = "HK-SAMPLE-1", day = "2026-12-02",
                domainRaw = "sleep", sleepHours = 7.25, importedAt = "2026-12-02T06:00:00.000Z",
            ),
        ),
        dismissedInsights = listOf(
            DismissedInsightDto(id = "1d000000-0000-4000-8000-00000000000d", signalKey = "summary.changes", dismissedAt = "2026-12-10T18:00:00.000Z"),
        ),
    )

    private fun goldenBytes(): ByteArray {
        val bytes = javaClass.getResourceAsStream("/golden/endo-export-ios-golden-v1.enc")?.use { it.readBytes() }
        assertNotNull("The committed iOS golden file is missing from src/test/resources/golden/.", bytes)
        return bytes!!
    }

    @Test
    fun theIosGoldenFile_opensOnAndroid() {
        val result = ExportCodec.decode(goldenBytes(), passphrase.toCharArray())
        assertTrue("A file written on iOS must open on Android. Got: $result", result is DecodeResult.Success)
        assertEquals(expected(), (result as DecodeResult.Success).envelope)
    }

    @Test
    fun theIosGoldenFile_mapsToEntities() {
        val envelope = (ExportCodec.decode(goldenBytes(), passphrase.toCharArray()) as DecodeResult.Success).envelope
        val bundle = ExportMapper.toEntities(envelope)
        assertEquals(2, bundle.dayEntries.size)
        assertEquals(java.time.LocalDate.of(2026, 12, 1).toEpochDay(), bundle.dayEntries.first().epochDay)
        // A logged zero stays a zero; a reading without a severity stays without one.
        assertEquals(0, bundle.factorReadings.first { it.kindRaw == "stress" }.level)
        assertEquals(null, bundle.symptomReadings.first { it.typeRaw == "fatigue" }.severity)
        // The half second of the iOS timestamp arrives.
        assertEquals(java.time.Instant.parse("2026-11-15T09:30:00.500Z").toEpochMilli(), bundle.treatmentStates.single().startedAtMillis)
        // The taken-medication row names the medication by the id Android knows it under.
        assertEquals(bundle.medications.single().id, bundle.factorReadings.first { it.kindRaw == "medication" }.valueRaw)
    }

    @Test
    fun theIosGoldenFile_refusesAWrongPassphrase() {
        val result = ExportCodec.decode(goldenBytes(), "not the passphrase".toCharArray())
        assertEquals(DecodeResult.Failure(ExportError.WrongPassphrase), result)
    }
}
