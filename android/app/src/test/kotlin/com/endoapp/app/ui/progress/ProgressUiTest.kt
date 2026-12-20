package com.endoapp.app.ui.progress

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasTestTag
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.preferencesDataStoreFile
import androidx.test.core.app.ApplicationProvider
import com.endoapp.app.content.Affirmations
import com.endoapp.app.content.AffirmationCopy
import com.endoapp.app.content.AvatarCopy
import com.endoapp.app.content.ProgressCopy
import com.endoapp.app.data.entities.DayEntry
import com.endoapp.app.designsystem.BloomTheme
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.LoggingProgress
import com.endoapp.app.CheckInRouter
import com.endoapp.app.ui.tracking.LogTabHost
import com.endoapp.app.wellbeing.WellbeingSettings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate

/**
 * The 1.1 Home extras on Android, on the JVM Compose lane: the week strip and run chip, the progress
 * screen with its month calendar, the companion picker, and the daily affirmation with its Settings
 * switch. Each test mirrors what the iOS screen does (same identifiers where iOS has them).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ProgressUiTest {

    @get:Rule
    val composeRule = createAndroidComposeRule<ComponentActivity>()

    private val today: LocalDate = LocalDate.of(2026, 12, 12)
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    @After
    fun tearDown() = scope.cancel()

    private fun settings() = WellbeingSettings(
        PreferenceDataStoreFactory.create(scope = scope) {
            ApplicationProvider.getApplicationContext<android.content.Context>().preferencesDataStoreFile("wellbeing_ui_${System.nanoTime()}")
        },
    )

    private fun entries(vararg days: LocalDate) = days.map { DayEntry(id = "e$it", epochDay = it.toEpochDay()) }

    private fun setHost(days: List<DayEntry>, wellbeing: WellbeingSettings? = null) {
        composeRule.setContent {
            BloomTheme {
                LogTabHost(
                    recentDays = MutableStateFlow(days),
                    router = CheckInRouter(),
                    onWithdraw = {},
                    today = today.toEpochDay(),
                    wellbeing = wellbeing,
                )
            }
        }
    }

    private fun state(value: String) = SemanticsMatcher("stateDescription = $value") {
        it.config.getOrNull(SemanticsProperties.StateDescription) == value
    }

    private fun description(value: String) = SemanticsMatcher("contentDescription = $value") {
        it.config.getOrNull(SemanticsProperties.ContentDescription)?.any { text -> text.contains(value) } == true
    }

    // --- Home: "Your week" ---

    @Test
    fun weekStrip_marksLoggedDays_andShowsTheRun() {
        // Logged the last three days up to yesterday; today is still open.
        setHost(entries(today.minusDays(3), today.minusDays(2), today.minusDays(1)))

        composeRule.onNodeWithTag("home.week.streak").assertTextEquals(ProgressCopy.streakLine(3))
        composeRule.onNodeWithTag("home.week.today").assertTextEquals(ProgressCopy.TODAY_OPEN)
        // Index 6 is today, 5 yesterday, 2 four days ago.
        composeRule.onNodeWithTag("home.week.day.6").assert(state("today, not logged")).assert(description("Saturday, December 12"))
        composeRule.onNodeWithTag("home.week.day.5").assert(state("logged")).assertHasClickAction()
        composeRule.onNodeWithTag("home.week.day.2").assert(state("not logged"))
    }

    @Test
    fun noRun_noChip() {
        setHost(entries(today.minusDays(4)))
        composeRule.onNodeWithTag("home.week").assertExists()
        composeRule.onNodeWithTag("home.week.streak").assertDoesNotExist()
    }

    @Test
    fun loggedToday_saysSo() {
        setHost(entries(today))
        composeRule.onNodeWithTag("home.week.today").assertTextEquals(ProgressCopy.TODAY_DONE)
        composeRule.onNodeWithTag("home.week.streak").assertTextEquals(ProgressCopy.streakLine(1))
        composeRule.onNodeWithTag("home.week.day.6").assert(state("today, logged"))
    }

    @Test
    fun tappingADay_opensThatDayInTheEditor() {
        setHost(entries(today.minusDays(1)))
        composeRule.onNodeWithTag("home.week.day.5").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("home.week").assertDoesNotExist()
        composeRule.onNodeWithTag("daylog.save").assertExists()
    }

    // --- The progress screen ---

    @Test
    fun progressScreen_showsTheThreeFigures_andTheCalendar() {
        // A 5-day run in November, one single day, and a 2-day run ending today.
        val days = (1..5).map { LocalDate.of(2026, 11, it) } + LocalDate.of(2026, 11, 20) + listOf(today.minusDays(1), today)
        setHost(entries(*days.toTypedArray()))

        composeRule.onNodeWithTag("home.week.openProgress").performScrollTo().performClick()
        composeRule.waitForIdle()

        composeRule.onNodeWithTag("log.route.progress").assertExists()
        composeRule.onNodeWithTag("progress.stat.current").assert(state("2")).assert(description(ProgressCopy.CURRENT_STREAK))
        composeRule.onNodeWithTag("progress.stat.longest").assert(state("5"))
        composeRule.onNodeWithTag("progress.stat.total").assert(state("8"))
        composeRule.onNodeWithTag("progress.calendar.month").assertTextEquals("December 2026")
        composeRule.onNodeWithTag("progress.day.2026-12-12").assert(state("today, logged")).assertIsEnabled()
        composeRule.onNodeWithTag("progress.day.2026-12-10").assert(state("not logged")).assertIsEnabled()
        // A day that has not happened cannot be opened.
        composeRule.onNodeWithTag("progress.day.2026-12-13").assertIsNotEnabled()
        // There is no month after the current one.
        composeRule.onNodeWithTag("progress.calendar.next").assertIsNotEnabled()

        composeRule.onNodeWithTag("progress.calendar.previous").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("progress.calendar.month").assertTextEquals("November 2026")
        composeRule.onNodeWithTag("progress.day.2026-11-03").assert(state("logged"))
        composeRule.onNodeWithTag("progress.day.2026-11-30").assertExists()
        composeRule.onNodeWithTag("progress.day.2026-11-31").assertDoesNotExist()
        composeRule.onNodeWithTag("progress.calendar.next").assertIsEnabled().performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("progress.calendar.month").assertTextEquals("December 2026")
        composeRule.onNodeWithTag("progress.gentleNote").assertTextEquals(ProgressCopy.GENTLE_NOTE)
    }

    @Test
    fun aCalendarDay_opensInTheEditor_andBackReturnsToTheCalendar() {
        setHost(entries(today))
        composeRule.onNodeWithTag("home.week.openProgress").performScrollTo().performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("progress.day.2026-12-10").performScrollTo().performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("daylog.save").assertExists()

        composeRule.runOnUiThread { composeRule.activity.onBackPressedDispatcher.onBackPressed() }
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("log.route.progress").assertExists()
    }

    // --- Companions ---

    @Test
    fun picker_offersUnlockedCompanions_andKeepsLockedOnesClosed() {
        var chosen: Avatar? = null
        var seen = -1
        // 7 logged days, every other day: goat (3), chick (5), cow (7) join; no run companion.
        val progress = LoggingProgress.of((0 until 7).map { today.minusDays(2L * it).toEpochDay() }, today)
        composeRule.setContent {
            BloomTheme {
                AvatarPickerScreen(progress = progress, current = Avatar.SHEEP, onSelect = { chosen = it }, onSeen = { seen = it }, onBack = {})
            }
        }
        composeRule.waitForIdle()
        assertEquals("the picker reports what it showed, so the Home hint goes away", 4, seen)

        composeRule.onNodeWithTag("companions.intro").assertTextEquals(AvatarCopy.INTRO)
        composeRule.onNodeWithTag("companions.cell.sheep").assert(state(AvatarCopy.SELECTED))
        composeRule.onNodeWithTag("companions.cell.cow").assertIsEnabled().assert(state("7 logged days"))
        // Locked: says what it takes and how far along that is; cannot be chosen.
        composeRule.onNodeWithTag("companions.grid").performScrollToNode(hasTestTag("companions.cell.chicken"))
        composeRule.onNodeWithTag("companions.cell.chicken").assertIsNotEnabled().assert(state("locked, 3 days in a row · 1 of 3"))
        composeRule.onNodeWithTag("companions.grid").performScrollToNode(hasTestTag("companions.cell.duck"))
        composeRule.onNodeWithTag("companions.cell.duck").assertIsNotEnabled().assert(state("locked, 14 logged days · 7 of 14"))

        composeRule.onNodeWithTag("companions.grid").performScrollToNode(hasTestTag("companions.cell.cow"))
        composeRule.onNodeWithTag("companions.cell.cow").performClick()
        assertEquals(Avatar.COW, chosen)
    }

    @Test
    fun home_showsTheChosenCompanion_andTheChoiceIsStored() {
        val wellbeing = settings()
        // Three logged days in a row: goat (3 logged days) and chicken (a 3-day run) have joined.
        setHost(entries(today.minusDays(2), today.minusDays(1), today), wellbeing)

        composeRule.waitUntil(5_000) { composeRule.onAllNodes(hasTestTag("home.avatarButton")).fetchSemanticsNodes().isNotEmpty() }
        composeRule.onNodeWithTag("home.avatarButton")
            .assert(description("${ProgressCopy.AVATAR_TITLE}: ${AvatarCopy.name(Avatar.SHEEP)}"))
            .assert(state(ProgressCopy.NEW_AVATAR))
        composeRule.onNodeWithTag("home.avatarButton").performClick()
        composeRule.waitForIdle()

        composeRule.onNodeWithTag("log.route.companions").assertExists()
        composeRule.onNodeWithTag("companions.cell.goat").performClick()
        composeRule.waitUntil(5_000) { runBlocking { wellbeing.prefs.first() }.selectedAvatarRaw == "goat" }
        composeRule.waitUntil(5_000) { runBlocking { wellbeing.prefs.first() }.seenUnlockedCount == 3 }

        composeRule.runOnUiThread { composeRule.activity.onBackPressedDispatcher.onBackPressed() }
        composeRule.waitUntil(5_000) {
            composeRule.onAllNodes(hasTestTag("home.avatarButton").and(description(AvatarCopy.name(Avatar.GOAT)))).fetchSemanticsNodes().isNotEmpty()
        }
        // Seen in the picker: the "new" hint is gone.
        composeRule.onNodeWithTag("home.avatarButton.new").assertDoesNotExist()
    }

    @Test
    fun withoutThePreferenceStore_noCompanionAndNoAffirmation() {
        setHost(entries(today))
        composeRule.onNodeWithTag("home.week").assertExists()
        composeRule.onNodeWithTag("home.avatarButton").assertDoesNotExist()
        composeRule.onNodeWithTag("home.affirmation").assertDoesNotExist()
    }

    // --- Daily affirmation ---

    @Test
    fun affirmation_showsTheDaysLine_andStepsOnRequest() {
        composeRule.setContent { BloomTheme { AffirmationCard(date = today) } }
        composeRule.onNodeWithTag("home.affirmation.text").assertTextEquals(Affirmations.line(today))
        composeRule.onNodeWithTag("home.affirmation.next").assertTextEquals(AffirmationCopy.SHOW_ANOTHER).performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("home.affirmation.text").assertTextEquals(Affirmations.line(today, offset = 1))
    }

    @Test
    fun affirmation_isOnByDefault_andTheSettingsSwitchTurnsItOff() {
        val wellbeing = settings()
        setHost(entries(today), wellbeing)
        composeRule.waitUntil(5_000) { composeRule.onAllNodes(hasTestTag("home.affirmation")).fetchSemanticsNodes().isNotEmpty() }
        composeRule.onNodeWithTag("home.affirmation.text").assertTextEquals(Affirmations.line(today))

        composeRule.onNodeWithTag("log.settingsButton").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("settings.affirmations").performScrollTo().performClick()
        composeRule.waitUntil(5_000) { !runBlocking { wellbeing.prefs.first() }.affirmationsEnabled }

        composeRule.onNodeWithTag("settings.back").performClick()
        composeRule.waitUntil(5_000) { composeRule.onAllNodes(hasTestTag("home.affirmation")).fetchSemanticsNodes().isEmpty() }
        assertTrue(composeRule.onAllNodes(hasTestTag("home.week")).fetchSemanticsNodes().isNotEmpty())
    }
}
