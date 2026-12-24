// EndoApp (:app) — Home (the Log tab's first screen). The same order as the iOS `HomeView` on `main`:
// greeting and date, the cycle card, ONE card for logging (the check-in as the primary action, the
// detailed editor as a link under it), the week, the affirmation, a static insight teaser, and the
// history. Copy comes from the registered [HomeCopy] and its neighbours; all targets are ≥48dp; the days
// and their summaries arrive from the consent-gated repository (the host never touches a DAO directly).
package com.endoapp.app.ui.tracking

import java.time.LocalTime
import com.endoapp.app.terminology.LocalTerminology
import com.endoapp.app.health.ui.HealthSourceBadge
import com.endoapp.app.domain.HomeHistory
import com.endoapp.app.domain.HomeDaySummary
import com.endoapp.app.domain.Greeting
import com.endoapp.app.designsystem.bloomInfoGlyph
import com.endoapp.app.designsystem.bloomButtonLabel
import com.endoapp.app.designsystem.BloomGlyphs
import com.endoapp.app.designsystem.BloomChip
import com.endoapp.app.content.HomeCopy
import com.endoapp.app.content.DayLogCopy
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.Offset
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.key
import androidx.compose.runtime.getValue
import androidx.compose.material3.TextButton
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.AlertDialog
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.remember
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.stateDescription
import com.endoapp.app.content.AvatarCopy
import com.endoapp.app.content.ProgressCopy
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.LoggingProgress
import com.endoapp.app.ui.progress.AffirmationCard
import com.endoapp.app.ui.progress.AvatarBadge
import com.endoapp.app.ui.progress.WeekCard
import com.endoapp.app.content.SettingsCopy
import com.endoapp.app.content.DateFormats
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.endoapp.app.content.ReportCopy
import com.endoapp.app.content.ShellCopy
import com.endoapp.app.content.TrackingCopy
import com.endoapp.app.data.entities.DayEntry
import com.endoapp.app.designsystem.BloomPrimaryButton
import com.endoapp.app.designsystem.EyebrowLabel
import com.endoapp.app.designsystem.LocalBloomColors
import com.endoapp.app.designsystem.bloomBody
import com.endoapp.app.designsystem.bloomCard
import com.endoapp.app.designsystem.bloomDisplay
import com.endoapp.app.designsystem.bloomH2
import com.endoapp.app.designsystem.bloomH3
import com.endoapp.app.domain.CycleSummary
import java.time.LocalDate

/** How many history rows Home shows at first, and how many "Show earlier days" adds (as on iOS). */
internal const val HISTORY_PAGE_SIZE = 30

/**
 * The Home content. [recentDays] is the live day history (newest first) off the repository and [history]
 * what each of those days holds; [onCheckIn], [onEditDay], and [onOpenSettings] push the corresponding
 * [TrackingRoute] on the in-Log stack. [onDeleteDay] runs only after the person confirmed it here.
 */
@Composable
fun LogHomeScreen(
    recentDays: List<DayEntry>,
    onCheckIn: () -> Unit,
    onLogToday: () -> Unit,
    onEditDay: (Long) -> Unit,
    onOpenSettings: () -> Unit,
    modifier: Modifier = Modifier,
    cycleSummary: CycleSummary? = null,
    today: LocalDate = LocalDate.now(),
    avatar: Avatar? = null,
    hasNewCompanion: Boolean = false,
    showAffirmation: Boolean = false,
    onOpenProgress: () -> Unit = {},
    onOpenCompanions: () -> Unit = {},
    greeting: Greeting = Greeting.at(LocalTime.now()),
    history: HomeHistory = HomeHistory.Loading,
    onDeleteDay: (Long) -> Unit = {},
) {
    val colors = LocalBloomColors.current
    // Logged days and runs: derived from the same day anchors the list below shows; nothing is stored.
    val progress = remember(recentDays, today) { LoggingProgress.of(recentDays.map { it.epochDay }, today) }
    var visibleDays by rememberSaveable { mutableIntStateOf(HISTORY_PAGE_SIZE) }
    var pendingDeletion by rememberSaveable { mutableStateOf<Long?>(null) }
    Column(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        // Header row: greeting + today's date on the left, a settings gear on the right.
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.Top,
        ) {
            Row(
                modifier = Modifier.weight(1f),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                // The chosen companion; opens the picker. A rose dot marks a companion that joined
                // since the picker was last opened.
                if (avatar != null) {
                    val companionLabel = "${ProgressCopy.AVATAR_TITLE}: ${AvatarCopy.name(avatar)}"
                    Box(
                        modifier = Modifier
                            .sizeIn(minWidth = 52.dp, minHeight = 52.dp)
                            .clickable(onClick = onOpenCompanions)
                            .testTag("home.avatarButton")
                            .clearAndSetSemantics {
                                role = Role.Button
                                contentDescription = companionLabel
                                if (hasNewCompanion) stateDescription = ProgressCopy.NEW_AVATAR
                                onClick(label = ProgressCopy.CHOOSE_AVATAR) { onOpenCompanions(); true }
                            },
                    ) {
                        AvatarBadge(avatar = avatar, size = 52.dp)
                        if (hasNewCompanion) {
                            Box(
                                modifier = Modifier
                                    .align(Alignment.TopEnd)
                                    .size(12.dp)
                                    .clip(CircleShape)
                                    .background(colors.rose)
                                    .border(2.dp, colors.canvas, CircleShape)
                                    .testTag("home.avatarButton.new"),
                            )
                        }
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    EyebrowLabel(HomeCopy.greeting(greeting), modifier = Modifier.testTag("home.greeting"))
                    Text(
                        text = DateFormats.weekdayMonthDayFull.format(today),
                        style = bloomDisplay,
                        color = colors.ink,
                        modifier = Modifier.testTag("home.date").semantics { heading() },
                    )
                }
            }
            Text(
                text = "⚙",
                style = bloomDisplay,
                color = colors.inkSecondary,
                modifier = Modifier
                    .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                    .clickable(onClick = onOpenSettings)
                    .testTag("log.settingsButton")
                    .semantics { role = Role.Button; contentDescription = SettingsCopy.TITLE },
            )
        }

        // The cycle card (iOS Home parity) — shown once the summary has been derived.
        cycleSummary?.let { CycleCard(it) }

        CheckInCard(onCheckIn = onCheckIn, onOpenEditor = onLogToday)

        // "Your week": the last seven days, the current run, and the way into the progress screen.
        WeekCard(
            progress = progress,
            today = today,
            onSelectDay = { day -> onEditDay(day.toEpochDay()) },
            onOpenProgress = onOpenProgress,
        )

        // The daily affirmation (can be turned off in Settings).
        if (showAffirmation) AffirmationCard(date = today)

        InsightTeaser()

        EyebrowLabel(HomeCopy.HISTORY, modifier = Modifier.semantics { heading() })
        if (recentDays.isEmpty()) {
            Text(
                text = HomeCopy.HISTORY_EMPTY,
                style = bloomBody,
                color = colors.inkSecondary,
                modifier = Modifier.fillMaxWidth().bloomCard().testTag("log.emptyState"),
            )
        } else {
            recentDays.take(visibleDays).forEach { entry ->
                key(entry.epochDay) {
                    HistoryRow(
                        date = LocalDate.ofEpochDay(entry.epochDay),
                        today = today,
                        history = history,
                        onEdit = { onEditDay(entry.epochDay) },
                        onDelete = { pendingDeletion = entry.epochDay },
                    )
                }
            }
            if (recentDays.size > visibleDays) {
                TextButton(
                    onClick = { visibleDays += HISTORY_PAGE_SIZE },
                    modifier = Modifier
                        .fillMaxWidth()
                        .sizeIn(minHeight = 48.dp)
                        .testTag("home.history.showEarlier"),
                ) { Text(HomeCopy.SHOW_EARLIER, style = bloomButtonLabel, color = colors.plum) }
            }
        }
    }

    pendingDeletion?.let { day ->
        DeleteDayDialog(
            date = LocalDate.ofEpochDay(day),
            onConfirm = {
                pendingDeletion = null
                onDeleteDay(day)
            },
            onDismiss = { pendingDeletion = null },
        )
    }
}

/**
 * The logging card: one primary action (the check-in for today) and, under it, the detailed editor as a
 * plain link, so the pain map and every other section stay one tap away.
 */
@Composable
private fun CheckInCard(onCheckIn: () -> Unit, onOpenEditor: () -> Unit) {
    val colors = LocalBloomColors.current
    Column(
        modifier = Modifier.fillMaxWidth().bloomCard(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            text = HomeCopy.CHECK_IN_TITLE,
            style = bloomH3,
            color = colors.ink,
            modifier = Modifier.semantics { heading() },
        )
        Text(text = HomeCopy.CHECK_IN_BODY, style = bloomBody, color = colors.inkSecondary)
        BloomPrimaryButton(
            text = TrackingCopy.LOG_TODAY_CTA,
            onClick = onCheckIn,
            modifier = Modifier.testTag("log.checkInCta"),
        )
        TextButton(
            onClick = onOpenEditor,
            modifier = Modifier
                .fillMaxWidth()
                .sizeIn(minHeight = 48.dp)
                .testTag("log.logTodayCta")
                // The arrow is decoration; a screen reader hears the words only.
                .semantics { contentDescription = HomeCopy.OPEN_EDITOR },
        ) { Text("${HomeCopy.OPEN_EDITOR} ›", style = bloomButtonLabel, color = colors.plum) }
    }
}

/** What the Insights tab is for. Fixed text, not a result: nothing here is read from the data. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun InsightTeaser() {
    val colors = LocalBloomColors.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .bloomCard()
            .testTag("home.insightTeaser")
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        // The chip wraps under the eyebrow when both do not fit (large text, German).
        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            EyebrowLabel(ShellCopy.TAB_INSIGHTS)
            BloomChip(text = HomeCopy.TEASER_CHIP, leadingIcon = bloomInfoGlyph)
        }
        Text(text = HomeCopy.TEASER_TITLE, style = bloomH3, color = colors.ink)
        Text(text = HomeCopy.TEASER_BODY, style = bloomBody, color = colors.inkSecondary)
    }
}

/**
 * One logged day: its date, a one-line summary, and the source badge when a value came from Health
 * Connect. A tap opens the day; touch and hold offers Edit and Delete, and TalkBack lists the same two
 * under its actions. testTag `log.editDay.<iso>`.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun HistoryRow(date: LocalDate, today: LocalDate, history: HomeHistory, onEdit: () -> Unit, onDelete: () -> Unit) {
    val colors = LocalBloomColors.current
    val term = LocalTerminology.current.bleedingTerm
    val shape = RoundedCornerShape(16.dp)
    var menuOpen by remember { mutableStateOf(false) }
    val summary = (history as? HomeHistory.Loaded)?.let { it.byDay[date.toEpochDay()] ?: HomeDaySummary() }
    Box {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(shape)
                .background(colors.surface)
                .border(1.dp, colors.strokeSubtle, shape)
                .combinedClickable(onClick = onEdit, onLongClick = { menuOpen = true })
                .testTag("log.editDay.$date")
                .semantics {
                    role = Role.Button
                    customActions = listOf(
                        CustomAccessibilityAction(HomeCopy.EDIT) { onEdit(); true },
                        CustomAccessibilityAction(DayLogCopy.DELETE_CONFIRM) { onDelete(); true },
                    )
                }
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(text = dayRowLabel(date, today), style = bloomBody.copy(fontWeight = FontWeight.SemiBold), color = colors.ink)
            when {
                summary != null -> Text(HomeCopy.summaryLine(summary, term), style = bloomBody, color = colors.inkSecondary)
                // Said out loud: an empty line would read as a day with nothing in it.
                history is HomeHistory.Failed -> Text(HomeCopy.LOAD_FAILED, style = bloomBody, color = colors.inkSecondary)
            }
            if (summary?.fromHealthConnect == true) HealthSourceBadge()
        }
        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }, containerColor = colors.card) {
            DropdownMenuItem(
                text = { Text(HomeCopy.EDIT, style = bloomBody, color = colors.ink) },
                onClick = { menuOpen = false; onEdit() },
                modifier = Modifier.testTag("home.dayRow.edit"),
            )
            DropdownMenuItem(
                text = { Text(DayLogCopy.DELETE_CONFIRM, style = bloomBody, color = colors.roseDeep) },
                onClick = { menuOpen = false; onDelete() },
                modifier = Modifier.testTag("home.dayRow.delete"),
            )
        }
    }
}

/** "Fri, Oct 30" in the current year, "Fri, Oct 30, 2025" otherwise — never a raw ISO key. */
private fun dayRowLabel(date: LocalDate, today: LocalDate): String =
    date.format(if (date.year == today.year) DateFormats.weekdayMonthDay else DateFormats.weekdayMonthDayYear)

/** The question before a day is deleted from the history: the date, then the editor's own sentence. */
@Composable
private fun DeleteDayDialog(date: LocalDate, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    val colors = LocalBloomColors.current
    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("home.dayRow.deleteDialog"),
        title = { Text(DayLogCopy.DELETE_TITLE, style = bloomH3, color = colors.ink) },
        text = {
            Text(
                "${DateFormats.weekdayMonthDayFull.format(date)}\n${DayLogCopy.DELETE_BODY}",
                style = bloomBody,
                color = colors.inkSecondary,
            )
        },
        confirmButton = {
            TextButton(onClick = onConfirm, modifier = Modifier.testTag("home.dayRow.deleteConfirm")) {
                Text(DayLogCopy.DELETE_CONFIRM, style = bloomButtonLabel, color = colors.rose)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss, modifier = Modifier.testTag("home.dayRow.deleteCancel")) {
                Text(DayLogCopy.CANCEL, style = bloomButtonLabel, color = colors.inkMuted)
            }
        },
        containerColor = colors.card,
    )
}

/**
 * The rose→plum cycle card (iOS `HomeView.cycleCard` + `CycleSummaryView`). Never a phantom cycle:
 * suppressed → only the off line; sparse → "not enough data yet"; derived → cycle day + an estimated next
 * window as a date RANGE + a confidence word, or, when the cycles vary too much for a useful range, a
 * line that says so. The ring in the corner is decoration: it shows no value and is not read out.
 */
@Composable
private fun CycleCard(summary: CycleSummary) {
    val colors = LocalBloomColors.current
    val soft = colors.onFill.copy(alpha = 0.82f)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(24.dp))
            .background(Brush.linearGradient(listOf(colors.heroStart, colors.heroEnd)))
            .padding(20.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .testTag("log.cycleSummary")
                .semantics(mergeDescendants = true) {},
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            // The first lines keep clear of the ring.
            EyebrowLabel(TrackingCopy.CYCLE_EYEBROW, color = colors.onFill.copy(alpha = 0.85f), modifier = Modifier.padding(end = RING_CLEARANCE))
            when {
                summary.isSuppressed ->
                    Text(ReportCopy.CYCLE_SUPPRESSED, style = bloomBody, color = soft, modifier = Modifier.padding(end = RING_CLEARANCE).testTag("log.cycleSummary.suppressed"))
                !summary.hasEnoughData ->
                    Text(TrackingCopy.CYCLE_NOT_ENOUGH_DATA, style = bloomBody, color = soft, modifier = Modifier.padding(end = RING_CLEARANCE).testTag("log.cycleSummary.notEnoughData"))
                else -> DerivedCycle(summary, soft)
            }
            BloomChip(
                text = HomeCopy.CYCLE_CHIP,
                leadingIcon = BloomGlyphs.calendarGlyph,
                tint = colors.onFill,
                background = colors.onFill.copy(alpha = 0.18f),
                borderColor = colors.onFill.copy(alpha = 0.3f),
                modifier = Modifier.padding(top = 8.dp),
            )
        }
        val ringColor = colors.onFill.copy(alpha = 0.65f)
        Canvas(Modifier.align(Alignment.TopEnd).size(44.dp).clearAndSetSemantics {}) {
            val stroke = 6.dp.toPx()
            drawArc(
                color = ringColor,
                startAngle = -90f,
                sweepAngle = 360f * 0.62f,
                useCenter = false,
                topLeft = Offset(stroke / 2, stroke / 2),
                size = Size(size.width - stroke, size.height - stroke),
                style = Stroke(width = stroke, cap = StrokeCap.Round),
            )
        }
    }
}

/** The ring's width plus a gap: text beside it wraps before it. */
private val RING_CLEARANCE = 56.dp

@Composable
private fun DerivedCycle(summary: CycleSummary, soft: Color) {
    val colors = LocalBloomColors.current
    summary.cycleDay?.let {
        Text(ReportCopy.cycleDayValue(it), style = bloomH2, color = colors.onFill, modifier = Modifier.padding(end = RING_CLEARANCE).testTag("log.cycleSummary.cycleDay"))
    }
    val window = summary.nextPeriod
    if (window != null) {
        val range = "${DateFormats.monthDay.format(window.start)} – ${DateFormats.monthDay.format(window.endInclusive)}"
        Text("${ReportCopy.CYCLE_NEXT_WINDOW_LABEL}: $range", style = bloomBody, color = soft, modifier = Modifier.testTag("log.cycleSummary.nextWindow"))
    } else if (summary.estimateWithheld) {
        Text(HomeCopy.CYCLE_WINDOW_WITHHELD, style = bloomBody, color = soft, modifier = Modifier.testTag("log.cycleSummary.windowWithheld"))
    }
    Text("${TrackingCopy.cycleConfidenceWord(summary.confidence)} · ${TrackingCopy.CYCLE_BASIS}", style = bloomBody, color = soft)
}
