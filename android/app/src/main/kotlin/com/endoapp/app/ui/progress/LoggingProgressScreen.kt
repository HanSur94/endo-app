// EndoApp (:app) — "Your progress": the three figures, the month calendar of logged days, the
// no-pressure note and the companion card. Compose port of the iOS `LoggingProgressView`.
//
// Everything is derived from the day anchors the Log tab already observes; nothing is stored. A day in
// the calendar opens in the day editor; a day that has not happened cannot be opened, and there is no
// month after the current one.
package com.endoapp.app.ui.progress

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.endoapp.app.content.AppStrings
import com.endoapp.app.content.AvatarCopy
import com.endoapp.app.content.DateFormats
import com.endoapp.app.content.ProgressCopy
import com.endoapp.app.content.SettingsCopy
import com.endoapp.app.designsystem.EyebrowLabel
import com.endoapp.app.designsystem.LocalBloomColors
import com.endoapp.app.designsystem.bloomBody
import com.endoapp.app.designsystem.bloomCard
import com.endoapp.app.designsystem.bloomChipLabel
import com.endoapp.app.designsystem.bloomH2
import com.endoapp.app.designsystem.bloomH3
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.LoggingProgress
import com.endoapp.app.domain.MonthGrid
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.TextStyle
import java.time.temporal.WeekFields

/**
 * @param progress the logged days and runs (derived by the host from the day anchors).
 * @param today the reference day.
 * @param avatar the companion to show on the companion card.
 * @param onOpenDay open a day (today or earlier) in the day editor.
 * @param onOpenCompanions open the companion picker.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LoggingProgressScreen(
    progress: LoggingProgress,
    today: LocalDate,
    avatar: Avatar,
    onOpenDay: (LocalDate) -> Unit,
    onOpenCompanions: () -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LocalBloomColors.current
    val currentMonth = YearMonth.from(today)
    // Saved as "yyyy-MM" so the shown month survives rotation.
    var monthText by rememberSaveable { mutableStateOf(currentMonth.toString()) }
    val month = runCatching { YearMonth.parse(monthText) }.getOrDefault(currentMonth).let { if (it.isAfter(currentMonth)) currentMonth else it }

    Scaffold(
        modifier = modifier.testTag("log.route.progress"),
        contentWindowInsets = WindowInsets.systemBars,
        topBar = {
            TopAppBar(
                title = { Text(ProgressCopy.SCREEN_TITLE, style = bloomH3, color = colors.ink) },
                navigationIcon = {
                    IconButton(
                        onClick = onBack,
                        modifier = Modifier.testTag("progress.back").semantics { contentDescription = SettingsCopy.CANCEL },
                    ) { Text("←", style = bloomH3, color = colors.ink) }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = colors.canvas),
            )
        },
        containerColor = colors.canvas,
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatTile(progress.currentStreak, ProgressCopy.CURRENT_STREAK, "progress.stat.current", Modifier.weight(1f))
                StatTile(progress.longestStreak, ProgressCopy.LONGEST_STREAK, "progress.stat.longest", Modifier.weight(1f))
                StatTile(progress.totalDays, ProgressCopy.TOTAL_DAYS, "progress.stat.total", Modifier.weight(1f))
            }

            CalendarCard(
                month = month,
                isCurrentMonth = month == currentMonth,
                progress = progress,
                today = today,
                onShift = { by -> monthText = month.plusMonths(by.toLong()).let { if (it.isAfter(currentMonth)) currentMonth else it }.toString() },
                onOpenDay = onOpenDay,
            )

            Text(
                text = ProgressCopy.GENTLE_NOTE,
                style = bloomBody,
                color = colors.inkSecondary,
                modifier = Modifier.padding(horizontal = 4.dp).testTag("progress.gentleNote"),
            )

            val companionLabel = "${ProgressCopy.AVATAR_TITLE}: ${AvatarCopy.name(avatar)}"
            Row(
                modifier = Modifier
                    .bloomCard()
                    .clickable(onClick = onOpenCompanions)
                    .testTag("progress.companion")
                    .semantics(mergeDescendants = true) { role = Role.Button; contentDescription = companionLabel },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                AvatarBadge(avatar = avatar, size = 56.dp)
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    EyebrowLabel(ProgressCopy.AVATAR_TITLE)
                    Text(AvatarCopy.name(avatar), style = bloomH3, color = colors.ink)
                    Text(ProgressCopy.CHOOSE_AVATAR, style = bloomBody, color = colors.inkSecondary)
                }
                Text("›", style = bloomBody, color = colors.inkMuted)
            }
        }
    }
}

/** One figure with its label, read as one element ("Days in a row, 3"). */
@Composable
private fun StatTile(value: Int, label: String, tag: String, modifier: Modifier = Modifier) {
    val colors = LocalBloomColors.current
    Column(
        modifier = modifier
            .bloomCard(padding = 12.dp)
            .sizeIn(minHeight = 64.dp)
            .testTag(tag)
            .clearAndSetSemantics { contentDescription = label; stateDescription = "$value" },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text("$value", style = bloomH2, color = colors.plum)
        Text(label, style = bloomChipLabel, color = colors.inkSecondary, textAlign = TextAlign.Center)
    }
}

@Composable
private fun CalendarCard(
    month: YearMonth,
    isCurrentMonth: Boolean,
    progress: LoggingProgress,
    today: LocalDate,
    onShift: (Int) -> Unit,
    onOpenDay: (LocalDate) -> Unit,
) {
    val colors = LocalBloomColors.current
    val firstDayOfWeek = WeekFields.of(AppStrings.locale).firstDayOfWeek
    Column(modifier = Modifier.bloomCard(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        EyebrowLabel(ProgressCopy.CALENDAR_TITLE)
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            MonthArrow("‹", ProgressCopy.PREVIOUS_MONTH, "progress.calendar.previous", enabled = true) { onShift(-1) }
            Text(
                text = DateFormats.monthYear.format(month.atDay(1)),
                style = bloomH3,
                color = colors.ink,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f).testTag("progress.calendar.month"),
            )
            // Nothing to see in a month that has not begun.
            MonthArrow("›", ProgressCopy.NEXT_MONTH, "progress.calendar.next", enabled = !isCurrentMonth) { onShift(1) }
        }
        Row(modifier = Modifier.fillMaxWidth()) {
            MonthGrid.weekdays(firstDayOfWeek).forEach { weekday ->
                Text(
                    text = weekday.getDisplayName(TextStyle.NARROW_STANDALONE, AppStrings.locale),
                    style = bloomChipLabel,
                    color = colors.inkMuted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f).clearAndSetSemantics {},
                )
            }
        }
        MonthGrid.cells(month, firstDayOfWeek).chunked(7).forEach { week ->
            Row(modifier = Modifier.fillMaxWidth()) {
                week.forEach { day ->
                    Box(modifier = Modifier.weight(1f).sizeIn(minHeight = 48.dp), contentAlignment = Alignment.Center) {
                        if (day != null) DayCell(day, progress, today, onOpenDay)
                    }
                }
                // Keep the last row's days under their weekday.
                repeat(7 - week.size) { Box(modifier = Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun DayCell(day: LocalDate, progress: LoggingProgress, today: LocalDate, onOpenDay: (LocalDate) -> Unit) {
    val logged = progress.isLogged(day)
    val isToday = day == today
    val isFuture = day.isAfter(today)
    val label = DateFormats.weekdayMonthDayFull.format(day)
    val state = ProgressCopy.dayState(logged, isToday)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .sizeIn(minHeight = 48.dp)
            // A day that has not happened cannot be logged.
            .clickable(enabled = !isFuture) { onOpenDay(day) }
            .testTag("progress.day.$day")
            .clearAndSetSemantics {
                role = Role.Button
                contentDescription = label
                stateDescription = state
                if (isFuture) disabled() else onClick { onOpenDay(day); true }
            },
        contentAlignment = Alignment.Center,
    ) {
        DayDot(dayNumber = day.dayOfMonth, logged = logged, isToday = isToday, isFuture = isFuture, size = 36.dp)
    }
}

@Composable
private fun MonthArrow(glyph: String, label: String, tag: String, enabled: Boolean, onClick: () -> Unit) {
    val colors = LocalBloomColors.current
    Box(
        modifier = Modifier
            .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
            .clickable(enabled = enabled, onClick = onClick)
            .testTag(tag)
            .clearAndSetSemantics {
                role = Role.Button
                contentDescription = label
                if (enabled) onClick { onClick(); true } else disabled()
            },
        contentAlignment = Alignment.Center,
    ) {
        Text(glyph, style = bloomH2, color = if (enabled) colors.plum else colors.inkMuted.copy(alpha = 0.5f))
    }
}
