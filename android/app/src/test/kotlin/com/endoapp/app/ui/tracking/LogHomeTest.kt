package com.endoapp.app.ui.tracking

import org.junit.Assert.assertEquals
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.cancel
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CoroutineScope
import java.time.LocalTime
import com.endoapp.insights.InsightConfidence
import com.endoapp.insights.FlowIntensity
import com.endoapp.app.wellbeing.WellbeingSettings
import com.endoapp.app.terminology.Terminology
import com.endoapp.app.terminology.LocalTerminology
import com.endoapp.app.terminology.BleedingTerm
import com.endoapp.app.domain.HomeDaySummary
import com.endoapp.app.domain.CycleSummary
import com.endoapp.app.content.HomeCopy
import com.endoapp.app.content.DayLogCopy
import androidx.test.core.app.ApplicationProvider
import androidx.datastore.preferences.preferencesDataStoreFile
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assert
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableLongStateOf
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import com.endoapp.app.CheckInRouter
import com.endoapp.app.data.entities.DayEntry
import com.endoapp.app.designsystem.BloomTheme
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.Rule
import java.time.LocalDate
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The Log-home host behavior (ATRK-01) on the JVM Robolectric+Compose lane: the real Log-home shows
 * the CTA + settings gear + honest empty state; the CTA pushes CheckIn onto the in-Log stack and
 * system back pops it (no NavHost); a recent day renders its editable row. Uses
 * `createAndroidComposeRule<ComponentActivity>()` to drive a committed system back through the real
 * `OnBackPressedDispatcher` (mirrors `ConsentedShellTest`).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class LogHomeTest {

    @get:Rule
    val composeRule = createAndroidComposeRule<ComponentActivity>()

    private fun setHost(
        days: List<DayEntry> = emptyList(),
        router: CheckInRouter = CheckInRouter(),
        today: Long = LocalDate.now().toEpochDay(),
        cycle: CycleSummary? = null,
        history: suspend () -> Map<Long, HomeDaySummary> = { emptyMap() },
        deleteDay: suspend (Long) -> Unit = {},
        term: BleedingTerm = BleedingTerm.BLEEDING,
        wellbeing: WellbeingSettings? = null,
        now: LocalTime = LocalTime.of(9, 0),
        recentDays: Flow<List<DayEntry>> = MutableStateFlow(days),
    ) {
        composeRule.setContent {
            BloomTheme {
                CompositionLocalProvider(LocalTerminology provides Terminology(term)) {
                    LogTabHost(
                        recentDays = recentDays,
                        router = router,
                        onWithdraw = {},
                        today = today,
                        loadCycleSummary = { cycle },
                        loadHistory = history,
                        deleteDay = deleteDay,
                        wellbeing = wellbeing,
                        now = { now },
                    )
                }
            }
        }
    }

    @Test
    fun default_showsCta_settingsGear_andEmptyState() {
        setHost()

        composeRule.onNodeWithTag("log.checkInCta").assertExists()
        composeRule.onNodeWithTag("log.settingsButton").assertExists()
        composeRule.onNodeWithTag("log.emptyState").assertExists()
    }

    @Test
    fun tappingCta_pushesCheckIn_andBackPopsToHome() {
        setHost()

        composeRule.onNodeWithTag("log.checkInCta").performClick()
        composeRule.waitForIdle()

        // The CheckIn route is shown; the home CTA is gone.
        composeRule.onNodeWithTag("log.route.checkIn").assertExists()
        composeRule.onNodeWithTag("log.checkInCta").assertDoesNotExist()

        // System back pops the in-Log stack back to home.
        composeRule.runOnUiThread {
            composeRule.activity.onBackPressedDispatcher.onBackPressed()
        }
        composeRule.waitForIdle()

        composeRule.onNodeWithTag("log.checkInCta").assertExists()
        composeRule.onNodeWithTag("log.route.checkIn").assertDoesNotExist()
    }

    @Test
    fun recentDay_rendersEditableRow_andNoEmptyState() {
        // epochDay 20000 = 2024-10-04.
        setHost(days = listOf(DayEntry(id = "d", epochDay = 20_000L)))

        composeRule.onNodeWithTag("log.editDay.2024-10-04").assertExists()
        composeRule.onNodeWithTag("log.emptyState").assertDoesNotExist()
    }

    @Test
    fun settingsGear_pushesSettings() {
        setHost()

        composeRule.onNodeWithTag("log.settingsButton").performClick()
        composeRule.waitForIdle()

        composeRule.onNodeWithTag("log.route.settings").assertExists()
    }

    @Test
    fun logTodayCta_isAlwaysVisible_andOpensTodaysEditor() {
        val today = 20_000L
        setHost(today = today)

        // Visible even with an empty history — the body map / detailed editor stay reachable.
        composeRule.onNodeWithTag("log.logTodayCta").assertExists()
        composeRule.onNodeWithTag("log.logTodayCta").performClick()
        composeRule.waitForIdle()

        // The Day Log editor for TODAY replaces the home (CTA gone; today's date is rendered).
        composeRule.onNodeWithTag("log.logTodayCta").assertDoesNotExist()
        composeRule.onNodeWithText(LocalDate.ofEpochDay(today).toString()).assertExists()
    }

    // --- What iOS Home shows since it has one primary action ---

    private val day = 20_000L // 2024-10-04, a Friday
    private fun entry(epochDay: Long) = DayEntry(id = "d$epochDay", epochDay = epochDay)
    private fun back() {
        composeRule.runOnUiThread { composeRule.activity.onBackPressedDispatcher.onBackPressed() }
        composeRule.waitForIdle()
    }

    @Test
    fun header_greetsByTheTimeOfDay_andNamesTheDate() {
        setHost(today = day, now = LocalTime.of(18, 30))
        composeRule.onNodeWithTag("home.greeting").assertTextEquals("GOOD EVENING")
        composeRule.onNodeWithTag("home.date").assertTextEquals("Friday, October 4")
    }

    @Test
    fun insightTeaser_isPlainText_andSaysWhatItIsNot() {
        setHost()
        composeRule.onNodeWithTag("home.insightTeaser").assert(hasText(HomeCopy.TEASER_CHIP)).assertHasNoClickAction()
    }

    private fun derived(withheld: Boolean) = CycleSummary(
        isSuppressed = false,
        cycleDay = 5,
        nextPeriod = if (withheld) null else LocalDate.of(2024, 10, 20)..LocalDate.of(2024, 10, 26),
        confidence = InsightConfidence.LOW,
        hasEnoughData = true,
        estimateWithheld = withheld,
    )

    @Test
    fun cycleCard_showsTheWindow_andTheEstimateChip() {
        setHost(today = day, cycle = derived(withheld = false))
        composeRule.onNodeWithTag("log.cycleSummary").assert(hasText(HomeCopy.CYCLE_CHIP))
        composeRule.onNodeWithTag("log.cycleSummary.nextWindow", useUnmergedTree = true).assertExists()
        composeRule.onNodeWithTag("log.cycleSummary.windowWithheld", useUnmergedTree = true).assertDoesNotExist()
    }

    @Test
    fun cycleCard_irregularCycles_sayThatThereIsNoWindow_andKeepTheCycleDay() {
        setHost(today = day, cycle = derived(withheld = true))
        composeRule.onNodeWithTag("log.cycleSummary.windowWithheld", useUnmergedTree = true).assertTextEquals(HomeCopy.CYCLE_WINDOW_WITHHELD)
        composeRule.onNodeWithTag("log.cycleSummary.nextWindow", useUnmergedTree = true).assertDoesNotExist()
        composeRule.onNodeWithTag("log.cycleSummary.cycleDay", useUnmergedTree = true).assertExists()
    }

    /** The app stayed open over midnight: no entry changed, but the cycle day did. */
    @Test
    fun cycleCard_isReadAgain_whenTheDateChanges() {
        val today = mutableLongStateOf(day)
        var cycleDay = 5
        composeRule.setContent {
            BloomTheme {
                LogTabHost(
                    recentDays = MutableStateFlow(emptyList<DayEntry>()),
                    router = CheckInRouter(),
                    onWithdraw = {},
                    today = today.longValue,
                    loadCycleSummary = { derived(withheld = false).copy(cycleDay = cycleDay) },
                )
            }
        }
        composeRule.onNodeWithTag("log.cycleSummary.cycleDay", useUnmergedTree = true).assert(hasText("5", substring = true))
        cycleDay = 6
        today.longValue = day + 1
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("log.cycleSummary.cycleDay", useUnmergedTree = true).assert(hasText("6", substring = true))
    }

    @Test
    fun history_saysWhatADayHolds_inThePersonsWord() {
        setHost(
            days = listOf(entry(day), entry(day - 1)),
            today = day,
            history = { mapOf(day to HomeDaySummary(2, FlowIntensity.LIGHT, 1, fromHealthConnect = true)) },
            term = BleedingTerm.PERIOD,
        )
        composeRule.onNodeWithTag("log.editDay.2024-10-04").assert(hasText("2 symptoms · period: light · 1 feeling"))
        composeRule.onNodeWithTag("log.editDay.2024-10-03").assert(hasText(HomeCopy.NOTE_ONLY))
        composeRule.onAllNodesWithTag("hc.sourceBadge").assertCountEquals(1)
    }

    @Test
    fun history_failedRead_isSaid_notShownAsAnEmptyDay() {
        setHost(days = listOf(entry(day)), today = day, history = { error("the store is closed") })
        composeRule.onNodeWithTag("log.editDay.2024-10-04").assert(hasText(HomeCopy.LOAD_FAILED))
        composeRule.onNodeWithText(HomeCopy.NOTE_ONLY).assertDoesNotExist()
    }

    /** An edit can change a day and leave its anchor row as it was: the same list arrives again. */
    @Test
    fun history_isReadAgain_whenTheStoreChanged_evenIfTheDayListIsTheSame() {
        val store = MutableSharedFlow<List<DayEntry>>(replay = 1)
        store.tryEmit(listOf(entry(day)))
        var symptoms = 1
        setHost(today = day, recentDays = store, history = { mapOf(day to HomeDaySummary(symptomCount = symptoms)) })
        composeRule.onNodeWithTag("log.editDay.2024-10-04").assert(hasText("1 symptom"))
        symptoms = 3
        store.tryEmit(listOf(entry(day)))
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("log.editDay.2024-10-04").assert(hasText("3 symptoms"))
    }

    @Test
    fun history_showsThirtyDays_andThirtyMoreOnRequest() {
        setHost(days = (0L until 65L).map { entry(day - it) }, today = day)
        fun date(back: Long) = "log.editDay.${LocalDate.ofEpochDay(day - back)}"
        composeRule.onNodeWithTag(date(29)).assertExists()
        composeRule.onNodeWithTag(date(30)).assertDoesNotExist()
        composeRule.onNodeWithTag("home.history.showEarlier").performScrollTo().performClick()
        composeRule.onNodeWithTag(date(59)).assertExists()
        composeRule.onNodeWithTag(date(60)).assertDoesNotExist()
        composeRule.onNodeWithTag("home.history.showEarlier").performScrollTo().performClick()
        composeRule.onNodeWithTag(date(64)).assertExists()
        composeRule.onNodeWithTag("home.history.showEarlier").assertDoesNotExist()
    }

    @Test
    fun touchAndHold_offersDelete_whichAsksFirst() {
        val deleted = mutableListOf<Long>()
        setHost(days = listOf(entry(day)), today = day, deleteDay = { deleted += it })
        val row = composeRule.onNodeWithTag("log.editDay.2024-10-04").performScrollTo()

        row.performTouchInput { longClick() }
        composeRule.onNodeWithTag("home.dayRow.delete").performClick()
        composeRule.onNodeWithTag("home.dayRow.deleteDialog").assertExists()
        composeRule.onNodeWithText("Friday, October 4\n${DayLogCopy.DELETE_BODY}").assertExists()
        composeRule.onNodeWithTag("home.dayRow.deleteCancel").performClick()
        composeRule.waitForIdle()
        assertEquals(emptyList<Long>(), deleted)

        row.performTouchInput { longClick() }
        composeRule.onNodeWithTag("home.dayRow.delete").performClick()
        composeRule.onNodeWithTag("home.dayRow.deleteConfirm").performClick()
        composeRule.waitForIdle()
        assertEquals(listOf(day), deleted)
        composeRule.onNodeWithTag("home.dayRow.deleteDialog").assertDoesNotExist()
    }

    /** TalkBack has no touch-and-hold menu to find, so the row carries both as actions. */
    @Test
    fun historyRow_carriesEditAndDeleteAsAccessibilityActions() {
        val deleted = mutableListOf<Long>()
        setHost(days = listOf(entry(day)), today = day, deleteDay = { deleted += it })
        val actions = composeRule.onNodeWithTag("log.editDay.2024-10-04").fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals(listOf(HomeCopy.EDIT, DayLogCopy.DELETE_CONFIRM), actions.map { it.label })
        composeRule.runOnUiThread { actions[1].action() }
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("home.dayRow.deleteDialog").assertExists()
        assertEquals(emptyList<Long>(), deleted)
    }

    @Test
    fun theDayEditorAndTheCheckIn_useThePersonsWord() {
        setHost(today = day, term = BleedingTerm.MENSTRUATION)
        composeRule.onNodeWithTag("log.logTodayCta").performScrollTo().performClick()
        composeRule.waitForIdle()
        composeRule.onAllNodesWithText("Menstruation", ignoreCase = true).assertCountEquals(1)
        back()
        composeRule.onNodeWithTag("log.checkInCta").performScrollTo().performClick()
        composeRule.waitForIdle()
        composeRule.onAllNodesWithText("Menstruation", ignoreCase = true).assertCountEquals(1)
    }

    @Test
    fun settings_leadToTheCompanionsAndTheProgressScreen_andBackReturnsToSettings() {
        val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
        try {
            val wellbeing = WellbeingSettings(
                PreferenceDataStoreFactory.create(scope = scope) {
                    ApplicationProvider.getApplicationContext<android.content.Context>().preferencesDataStoreFile("home_${System.nanoTime()}")
                },
            )
            setHost(today = day, wellbeing = wellbeing)
            composeRule.onNodeWithTag("log.settingsButton").performClick()
            for ((row, route) in listOf("settings.companions" to "log.route.companions", "settings.progress" to "log.route.progress")) {
                composeRule.waitUntil(5_000) { composeRule.onAllNodesWithTag(row).fetchSemanticsNodes().isNotEmpty() }
                composeRule.onNodeWithTag(row).performScrollTo().performClick()
                composeRule.waitForIdle()
                composeRule.onNodeWithTag(route).assertExists()
                back()
                composeRule.onNodeWithTag("log.route.settings").assertExists()
            }
        } finally {
            scope.cancel()
        }
    }
}
