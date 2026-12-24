// EndoApp (:app) — the intra-Log host (ATRK-01). Owns the in-Log `rememberSaveable` stack, renders
// the current route, pops on system back when nested, and observes the (non-sensitive)
// [CheckInRouter] flag — but ONLY here, inside the consented Log subtree (threat T-20-11), so a
// reminder deep-link lands on the consent gate first and can never construct health UI pre-consent.
//
// NO `NavHost`, NO navigation dependency. The CheckIn (Plan 02), DayLog (Plan 03), and Settings
// (Plan 04) arms all render their real screens now. This host stays free of any notification API — the
// [onDayLogged] seam is where Plan 05 wires the reminder auto-suppress consumer. Persistence + the
// Settings med/treatment writes are injected as seams (Check-In MERGES via [persistDay]; the Day Log
// editor REPLACES the whole day via [persistDayLog]) so the host imports no DAO.
package com.endoapp.app.ui.tracking

import kotlinx.coroutines.CancellationException
import java.time.LocalTime
import com.endoapp.app.terminology.TerminologySettings
import com.endoapp.app.domain.HomeHistory
import com.endoapp.app.domain.HomeDaySummary
import com.endoapp.app.domain.Greeting
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.LoggingProgress
import com.endoapp.app.ui.progress.AvatarPickerScreen
import com.endoapp.app.ui.progress.LoggingProgressScreen
import com.endoapp.app.wellbeing.WellbeingSettings
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.endoapp.app.CheckInRouter
import com.endoapp.app.data.entities.DayEntry
import com.endoapp.app.data.entities.Medication
import com.endoapp.app.domain.CycleSummary
import com.endoapp.app.export.ExportImportViewModel
import com.endoapp.app.export.ui.ExportImportHost
import com.endoapp.app.health.HealthConnectController
import com.endoapp.app.health.ui.HealthImportHost
import com.endoapp.app.reminders.ReminderController
import com.endoapp.app.report.ui.ReportBuilderHost
import com.endoapp.app.report.ui.ReportBuilderViewModel
import com.endoapp.app.ui.settings.SettingsScreen
import java.time.LocalDate
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

/**
 * The Log-tab host. [recentDays] is the live day history off the consent-gated repository;
 * [router] is observed here (and nowhere pre-consent) to push [TrackingRoute.CheckIn] on a
 * reminder deep-link; [onWithdraw] backs the graduated Settings withdraw-consent control (re-gates the
 * app); [onDayLogged] is the fire-and-forget seam Plan 05 wires to the reminder
 * auto-suppress consumer (kept here so this host imports no notification API).
 *
 * The Daily Check-In persistence is injected as seams so the host stays free of any DAO and the
 * check-in is testable off a fake repository: [persistDay] writes the mapped rows through the
 * consent-gated repository, [loadYesterday] reads yesterday's draft (the sticky-context source), and
 * [today] supplies the epoch-day the check-in records against. Their production wiring is threaded from
 * the composition root; the defaults keep the Phase-19 call sites (and the shell/gate tests) compiling.
 */
@Composable
fun LogTabHost(
    recentDays: Flow<List<DayEntry>>,
    router: CheckInRouter,
    onWithdraw: () -> Unit,
    modifier: Modifier = Modifier,
    onDayLogged: () -> Unit = {},
    persistDay: suspend (DayLogRows) -> Unit = {},
    persistDayLog: suspend (DayLogRows) -> Unit = {},
    loadYesterday: suspend () -> DayDraft? = { null },
    loadDay: suspend (Long) -> DayDraft? = { null },
    loadCycleSummary: suspend () -> CycleSummary? = { null },
    deleteDay: suspend (Long) -> Unit = {},
    medications: Flow<List<Medication>> = emptyFlow(),
    addMedication: suspend (Medication) -> Unit = {},
    archiveMedication: suspend (Medication) -> Unit = {},
    loadSuppressed: suspend () -> Boolean = { false },
    setSuppressed: suspend (Boolean) -> Unit = {},
    reminders: ReminderController? = null,
    healthConnect: HealthConnectController? = null,
    exportImport: ExportImportViewModel? = null,
    report: ReportBuilderViewModel? = null,
    today: Long = LocalDate.now().toEpochDay(),
    wellbeing: WellbeingSettings? = null,
    terminology: TerminologySettings? = null,
    loadHistory: suspend () -> Map<Long, HomeDaySummary> = { emptyMap() },
    now: () -> LocalTime = LocalTime::now,
) {
    val stack = rememberTrackingBackStack()
    // The day list, and a counter that moves with every change of the store. An edit can change a day
    // without changing its anchor row, so the list alone would not tell Home to read the day again.
    var storeRevision by remember { mutableIntStateOf(0) }
    val days by produceState(emptyList<DayEntry>(), recentDays) {
        recentDays.collect {
            value = it
            storeRevision += 1
        }
    }
    val scope = rememberCoroutineScope()

    // The Home extras (companion, affirmation). Their preferences are display preferences in their own
    // store; until they have loaded (or when the store is not wired) nothing of them is shown, so the
    // card never flashes on for a person who turned it off.
    val wellbeingPrefs by (wellbeing?.prefs ?: flowOf(null)).collectAsState(initial = null)
    val terminologyPrefs by remember(terminology) { terminology?.prefs ?: flowOf(null) }.collectAsState(initial = null)
    val todayDate = LocalDate.ofEpochDay(today)
    val progress = remember(days, today) { LoggingProgress.of(days.map { it.epochDay }, todayDate) }
    val avatar = wellbeingPrefs?.let { Avatar.resolved(it.selectedAvatarRaw, progress) }
    val hasNewCompanion = wellbeingPrefs?.let { Avatar.unlocked(progress).size > it.seenUnlockedCount } ?: false

    // Observe the deep-link flag ONLY inside this consented subtree: on set, push CheckIn + reset.
    LaunchedEffect(router.pendingCheckIn) {
        if (router.pendingCheckIn) {
            stack.push(TrackingRoute.CheckIn)
            router.pendingCheckIn = false
        }
    }

    // System back pops the in-Log stack only when nested; at LogHome it defers to the Phase-19
    // predictive-back-to-Log / exit rule (this handler does not register).
    BackHandler(enabled = stack.canPop) { stack.pop() }

    Box(modifier = modifier.fillMaxSize()) {
        when (val route = stack.current) {
            TrackingRoute.LogHome -> LogHomeScreen(
                cycleSummary = produceState<CycleSummary?>(null, storeRevision, today) { value = loadCycleSummary() }.value,
                history = produceState<HomeHistory>(HomeHistory.Loading, storeRevision) {
                    value = try {
                        HomeHistory.Loaded(loadHistory())
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        HomeHistory.Failed
                    }
                }.value,
                greeting = greetingNow(now),
                onDeleteDay = { day -> scope.launch { deleteDay(day) } },
                recentDays = days,
                onCheckIn = { stack.push(TrackingRoute.CheckIn) },
                onLogToday = { stack.push(TrackingRoute.DayLog(today)) },
                onEditDay = { epochDay -> stack.push(TrackingRoute.DayLog(epochDay)) },
                onOpenSettings = { stack.push(TrackingRoute.Settings) },
                today = todayDate,
                avatar = avatar,
                hasNewCompanion = hasNewCompanion,
                showAffirmation = wellbeingPrefs?.affirmationsEnabled == true,
                onOpenProgress = { stack.push(TrackingRoute.Progress) },
                onOpenCompanions = { stack.push(TrackingRoute.Companions) },
            )
            TrackingRoute.Progress -> LoggingProgressScreen(
                progress = progress,
                today = todayDate,
                avatar = avatar ?: Avatar.starter,
                onOpenDay = { day -> stack.push(TrackingRoute.DayLog(day.toEpochDay())) },
                onOpenCompanions = { stack.push(TrackingRoute.Companions) },
                onBack = { stack.pop() },
            )
            TrackingRoute.Companions -> AvatarPickerScreen(
                progress = progress,
                current = avatar ?: Avatar.starter,
                onSelect = { chosen -> scope.launch { wellbeing?.selectAvatar(chosen.raw) } },
                onSeen = { count -> scope.launch { wellbeing?.markSeen(count) } },
                onBack = { stack.pop() },
            )
            TrackingRoute.CheckIn -> DailyCheckInScreen(
                // The day the check-in was opened on, also when midnight passes while it is open.
                today = remember { today },
                loadYesterday = loadYesterday,
                persistDay = persistDay,
                onDayLogged = onDayLogged,
                onDismiss = { stack.pop() },
                modifier = Modifier.testTag("log.route.checkIn"),
            )
            is TrackingRoute.DayLog -> DayLogEditorScreen(
                epochDay = route.epochDay,
                loadDay = loadDay,
                persistDay = persistDayLog, // the editor REPLACES the whole day (honest deselect)
                deleteDay = deleteDay,
                onDayLogged = onDayLogged,
                onDismiss = { stack.pop() },
            )
            TrackingRoute.Settings -> SettingsScreen(
                onWithdraw = onWithdraw,
                onBack = { stack.pop() },
                reminders = reminders,
                healthConnect = healthConnect,
                onConnectHealth = { stack.push(TrackingRoute.HealthImport) },
                exportImport = exportImport,
                onOpenExportImport = { stack.push(TrackingRoute.ExportImport) },
                report = report,
                onOpenReport = { stack.push(TrackingRoute.Report) },
                medications = medications,
                onAddMedication = addMedication,
                onArchiveMedication = archiveMedication,
                loadSuppressed = loadSuppressed,
                onSetSuppressed = setSuppressed,
                affirmationsEnabled = wellbeingPrefs?.affirmationsEnabled,
                onSetAffirmationsEnabled = { on -> wellbeing?.setAffirmationsEnabled(on) },
                onOpenCompanions = { stack.push(TrackingRoute.Companions) },
                onOpenProgress = { stack.push(TrackingRoute.Progress) },
                terminology = terminologyPrefs,
                onSetBleedingTerm = { terminology?.setBleedingTerm(it) },
                onSetPronouns = { terminology?.setPronouns(it) },
                onSetDisplayName = { terminology?.setDisplayName(it) },
            )
            // The Health Connect connect/import screen — reachable ONLY via the Settings connect entry,
            // which is itself rendered only when a controller is threaded (Consented arm). Guarded on a
            // non-null controller so an unwired build can never construct the import surface.
            TrackingRoute.HealthImport -> healthConnect?.let { controller ->
                HealthImportHost(controller = controller, onClose = { stack.pop() })
            }
            // The encrypted export/import screen — reachable ONLY via the Settings "Your data" entry,
            // itself rendered only when the seam is threaded (Consented arm). Guarded on a non-null
            // ViewModel so an unwired build can never construct the export/import surface (T-23-10).
            TrackingRoute.ExportImport -> exportImport?.let { viewModel ->
                ExportImportHost(viewModel = viewModel, onClose = { stack.pop() })
            }
            // The PDF report builder — reachable ONLY via the Settings "Export report" entry, itself
            // rendered only when the seam is threaded (Consented arm). Guarded on a non-null ViewModel so
            // an unwired build can never construct the report surface (T-24-11).
            TrackingRoute.Report -> report?.let { viewModel ->
                ReportBuilderHost(viewModel = viewModel, onClose = { stack.pop() })
            }
        }
    }
}

/** The greeting for the current time, looked up again whenever the app comes back to the front. */
@Composable
private fun greetingNow(now: () -> LocalTime): Greeting {
    var greeting by remember { mutableStateOf(Greeting.at(now())) }
    LifecycleResumeEffect(Unit) {
        greeting = Greeting.at(now())
        onPauseOrDispose {}
    }
    return greeting
}
