package com.endoapp.app.domain

import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.content.AvatarCopy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.LocalDate

/**
 * Mirrors the iOS `AvatarTests` case for case, and compares the ladder with the Swift source so a
 * change on one platform that is not made on the other fails here.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AvatarTest {

    private val today: LocalDate = LocalDate.of(2026, 12, 12)

    /** `count` consecutive logged days ending today. */
    private fun run(count: Int) = LoggingProgress.of((0 until count).map { today.minusDays(it.toLong()).toEpochDay() }, today)

    /** `count` logged days, every OTHER day — a total without any run longer than 1. */
    private fun scattered(count: Int) = LoggingProgress.of((0 until count).map { today.minusDays(2L * it).toEpochDay() }, today)

    @Test
    fun aNewInstall_hasExactlyTheStarter() {
        assertEquals(listOf(Avatar.SHEEP), Avatar.unlocked(LoggingProgress.empty))
        assertEquals(Avatar.SHEEP, Avatar.starter)
        assertEquals(AvatarRequirement.Starter, Avatar.SHEEP.requirement)
    }

    @Test
    fun totals_unlockWithoutAnyRun() {
        val p = scattered(7)
        assertEquals(1, p.longestStreak)
        assertTrue(Avatar.GOAT.isUnlocked(p))
        assertTrue(Avatar.COW.isUnlocked(p))
        assertFalse(Avatar.CHICKEN.isUnlocked(p))
        assertFalse(Avatar.DUCK.isUnlocked(p))
    }

    @Test
    fun aRun_unlocksTheRunCompanions() {
        assertFalse(Avatar.CHICKEN.isUnlocked(run(2)))
        assertTrue(Avatar.CHICKEN.isUnlocked(run(3)))
        assertTrue(Avatar.RABBIT.isUnlocked(run(7)))
        assertFalse(Avatar.DOG.isUnlocked(run(13)))
        assertTrue(Avatar.DOG.isUnlocked(run(14)))
        assertFalse(Avatar.SQUIRREL.isUnlocked(run(4)))
        assertTrue(Avatar.SQUIRREL.isUnlocked(run(5)))
        assertFalse(Avatar.ALPACA.isUnlocked(run(29)))
        assertTrue(Avatar.ALPACA.isUnlocked(run(30)))
    }

    @Test
    fun theLastCompanion_joinsAt180LoggedDays() {
        assertFalse(Avatar.UNICORN.isUnlocked(scattered(179)))
        assertTrue(Avatar.UNICORN.isUnlocked(scattered(180)))
        assertEquals(Avatar.UNICORN, Avatar.entries.last())
    }

    /** The requirement is the LONGEST run, so a companion earned by a run stays after the run ends. */
    @Test
    fun aCompanionEarnedByARun_staysWhenTheRunEnds() {
        val p = LoggingProgress.of((10 until 17).map { today.minusDays(it.toLong()).toEpochDay() }, today)
        assertEquals(0, p.currentStreak)
        assertTrue(Avatar.RABBIT.isUnlocked(p))
    }

    @Test
    fun everyCompanionIsReachable_andTheLadderOnlyGrows() {
        assertEquals(Avatar.entries.size, Avatar.unlocked(run(180)).size)
        var previous = emptySet<Avatar>()
        for (days in 0..180) {
            val now = Avatar.unlocked(run(days)).toSet()
            assertTrue("Logging one more day must never lock a companion (day $days).", now.containsAll(previous))
            previous = now
        }
    }

    @Test
    fun resolved_neverShowsALockedOrUnknownCompanion() {
        assertEquals(Avatar.SHEEP, Avatar.resolved(null, LoggingProgress.empty))
        assertEquals(Avatar.SHEEP, Avatar.resolved("dragon", run(180)))
        assertEquals(Avatar.SHEEP, Avatar.resolved(Avatar.COW.raw, run(2)))
        assertEquals(Avatar.COW, Avatar.resolved(Avatar.COW.raw, run(7)))
    }

    @Test
    fun progressCount_isClampedToTheRequirement() {
        assertNull(Avatar.SHEEP.progressCount(run(5)))
        assertEquals(3 to 7, Avatar.COW.progressCount(run(3)))
        assertEquals(3 to 3, Avatar.GOAT.progressCount(run(50)))
    }

    @Test
    fun names_areDistinctAndNonEmpty() {
        assertEquals(24, Avatar.entries.size)
        assertEquals(24, Avatar.entries.map(AvatarCopy::name).toSet().size)
        for (avatar in Avatar.entries) {
            assertTrue(AvatarCopy.name(avatar).isNotBlank() && AvatarCopy.requirementText(avatar).isNotBlank())
        }
    }

    /** Every companion has its picture — a missing one would show an empty badge. */
    @Test
    fun everyCompanion_hasItsIllustration() {
        val resources = ApplicationProvider.getApplicationContext<android.content.Context>().resources
        assertEquals(24, Avatar.entries.map { it.imageRes }.toSet().size)
        for (avatar in Avatar.entries) {
            assertNotNull("Missing picture for ${avatar.raw}", resources.getDrawable(avatar.imageRes, null))
        }
    }

    /** No two companions share a requirement, so each rung of the ladder brings exactly one. */
    @Test
    fun requirements_areDistinct() {
        val described = Avatar.entries.map(AvatarCopy::requirementText)
        assertEquals(described.size, described.toSet().size)
    }

    // --- Parity with the iOS sources ---

    private val root: File get() = File(System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set"))

    @Test
    fun ladder_equalsTheSwiftLadder() {
        val swift = File(root, "Sources/EndoApp/Domain/Avatar.swift").readText()
        val order = Regex("""^    case (\w+)$""", RegexOption.MULTILINE).findAll(swift).map { it.groupValues[1] }.toList()
        assertEquals("the same companions in the same order", order, Avatar.entries.map { it.raw })

        val rung = Regex("""case \.(\w+):\s+return \.(starter|totalDays\((\d+)\)|streak\((\d+)\))""")
        val requirements = rung.findAll(swift).associate { m ->
            m.groupValues[1] to when {
                m.groupValues[2] == "starter" -> AvatarRequirement.Starter
                m.groupValues[2].startsWith("totalDays") -> AvatarRequirement.TotalDays(m.groupValues[3].toInt())
                else -> AvatarRequirement.Streak(m.groupValues[4].toInt())
            }
        }
        assertEquals(24, requirements.size)
        for (avatar in Avatar.entries) assertEquals("requirement of ${avatar.raw}", requirements[avatar.raw], avatar.requirement)

        val names = Regex("""case \.(\w+):\s+return String\(localized: "([^"]+)"\)""").findAll(swift)
            .associate { it.groupValues[1] to it.groupValues[2] }
        for (avatar in Avatar.entries) assertEquals("English name of ${avatar.raw}", names[avatar.raw], AvatarCopy.name(avatar))
    }

    @Test
    fun pictures_areTheIosPictures() {
        for (avatar in Avatar.entries) {
            val ios = File(root, "Sources/EndoApp/Resources/Assets.xcassets/Companions/companion-${avatar.raw}.imageset/companion-${avatar.raw}.png")
            val snake = avatar.raw.replace(Regex("([A-Z])")) { "_" + it.value.lowercase() }
            val android = File(root, "android/app/src/main/res/drawable-nodpi/companion_$snake.png")
            assertTrue("iOS picture for ${avatar.raw}", ios.isFile)
            assertTrue("Android picture for ${avatar.raw}", android.isFile)
            assertTrue("${avatar.raw}: the Android picture is a copy of the iOS one", ios.readBytes().contentEquals(android.readBytes()))
        }
    }
}
