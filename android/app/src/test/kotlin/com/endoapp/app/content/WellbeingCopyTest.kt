package com.endoapp.app.content

import com.endoapp.app.domain.Avatar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.LocalDate

/**
 * The daily affirmation and the progress copy: the iOS wording, the iOS order, and the iOS choice of
 * the day's line. The claims scans themselves run in `CopyAuditTest` (English), `GermanCopyTest`
 * (German) and `StringResourcesTest` (both files); this test pins that these sources are registered
 * with them, and the selection rule.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class WellbeingCopyTest {

    private val root: File get() = File(System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set"))

    private val swiftLines: List<String> by lazy {
        val swift = File(root, "Sources/EndoApp/Content/Affirmations.swift").readText()
        val block = swift.substringAfter("static let all: [String] = [").substringBefore("\n    ]")
        Regex("""String\(localized: "([^"]+)"\),""").findAll(block).map { it.groupValues[1] }.toList()
    }

    @Test
    fun theLinesAreTheIosLines_inTheIosOrder() {
        assertEquals(32, swiftLines.size)
        assertEquals(swiftLines, Affirmations.all)
        assertEquals(32, Affirmations.all.toSet().size)
    }

    @Test
    fun theSameLineAllDay_aDifferentOneTomorrow() {
        val day = LocalDate.of(2026, 12, 20)
        assertEquals(Affirmations.line(day), Affirmations.line(day))
        assertNotEquals(Affirmations.line(day), Affirmations.line(day.plusDays(1)))
        // 32 consecutive days show all 32 lines once.
        assertEquals(32, (0L until 32).map { Affirmations.line(day.plusDays(it)) }.toSet().size)
    }

    /** iOS picks `ordinality(of: .day, in: .era) % 32`; that ordinal is 719 163 on 1970-01-01 and
     *  739 970 on 2026-12-20 (read from Foundation). Both apps therefore show the same line. */
    @Test
    fun theDaysLineIsTheOneIosShows() {
        assertEquals((719_163 % 32), Affirmations.index(LocalDate.of(1970, 1, 1)))
        assertEquals((739_970 % 32), Affirmations.index(LocalDate.of(2026, 12, 20)))
        assertEquals((738_945 % 32), Affirmations.index(LocalDate.of(2024, 2, 29)))
        assertEquals(swiftLines[739_970 % 32], Affirmations.line(LocalDate.of(2026, 12, 20)))
    }

    @Test
    fun showADifferentOne_stepsThroughTheList_andIsTotal() {
        val day = LocalDate.of(2026, 12, 20)
        val base = Affirmations.index(day)
        assertEquals((base + 1) % 32, Affirmations.index(day, offset = 1))
        assertEquals(base, Affirmations.index(day, offset = 32))
        assertEquals(Math.floorMod(base - 1, 32), Affirmations.index(day, offset = -1))
        // Any date, any offset: always a valid position.
        for (d in listOf(LocalDate.MIN.plusDays(1), LocalDate.of(1, 1, 1), LocalDate.of(9999, 12, 31))) {
            for (offset in listOf(Int.MIN_VALUE, -33, 0, 31, Int.MAX_VALUE)) {
                assertTrue(Affirmations.index(d, offset) in 0 until 32)
            }
        }
    }

    @Test
    fun runAndTotalLines_haveASingularForm() {
        assertEquals("1 day in a row", ProgressCopy.streakLine(1))
        assertEquals("7 days in a row", ProgressCopy.streakLine(7))
        assertEquals("1 day logged", ProgressCopy.totalLine(1))
        assertEquals("30 days logged", ProgressCopy.totalLine(30))
        assertEquals("today, logged", ProgressCopy.dayState(logged = true, isToday = true))
        assertEquals("not logged", ProgressCopy.dayState(logged = false, isToday = false))
        assertEquals("3 of 7", AvatarCopy.progress(3, 7))
        assertEquals("7 logged days", AvatarCopy.requirementText(Avatar.COW))
        assertEquals("3 days in a row", AvatarCopy.requirementText(Avatar.CHICKEN))
        assertEquals("With you from day one", AvatarCopy.requirementText(Avatar.SHEEP))
    }

    @Test
    fun allOfItIsRegisteredForTheClaimsScans() {
        val registered = CopyAuditRegistry.sources
        for (source in listOf(ProgressCopy, Affirmations, AffirmationCopy, AvatarCopy)) {
            assertTrue("${source::class.simpleName} is in CopyAuditRegistry", source in registered)
        }
        val all = CopyAuditRegistry.allAuditableStrings
        assertTrue(all.containsAll(Affirmations.all))
        assertTrue(all.contains(ProgressCopy.GENTLE_NOTE) && all.contains(AvatarCopy.INTRO))
        // Every requirement sentence of the ladder is scanned, not one sample.
        assertEquals(24, Avatar.entries.map(AvatarCopy::requirementText).count { it in all })
    }

    @Test
    @Config(sdk = [34], qualifiers = "de")
    fun germanIsTheIosGerman() {
        AppStrings.install(androidx.test.core.app.ApplicationProvider.getApplicationContext())
        val catalog = File(root, "Sources/EndoApp/Resources/Localizable.xcstrings").readText()
        // The German value of a key, read from the iOS catalog without a JSON dependency.
        fun german(english: String): String {
            val key = "\"" + english.replace("\"", "\\\"") + "\" : {"
            val entry = catalog.substringAfter(key).substringAfter("\"de\" : {").substringAfter("\"value\" : \"")
            return entry.substringBefore("\"\n").replace("\\\"", "\"")
        }
        assertEquals(swiftLines.map(::german), Affirmations.all)
        assertEquals(german("Your week"), ProgressCopy.WEEK_TITLE)
        assertEquals(german("Rest days are part of it. A run simply picks up again on your next check-in."), ProgressCopy.GENTLE_NOTE)
        assertEquals("1 Tag in Folge", ProgressCopy.streakLine(1))
        assertEquals("7 Tage in Folge", ProgressCopy.streakLine(7))
        assertEquals("3 von 7", AvatarCopy.progress(3, 7))
        assertEquals(german("Sheep"), AvatarCopy.name(Avatar.SHEEP))
        assertEquals(german("Red panda"), AvatarCopy.name(Avatar.RED_PANDA))
        assertEquals(german("Daily affirmation"), AffirmationCopy.SETTINGS_TOGGLE)
    }
}
