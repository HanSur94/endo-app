// EndoApp (:app) — the shared pieces of the logged-days surfaces: the day dot, the Home week strip,
// the companion badge and the daily affirmation card. Compose ports of the iOS `DayDot`,
// `WeekStripView`, `AvatarBadge` and `AffirmationCard`.
//
// Everything here is presentational. The affirmation card reads nothing from the log: an affirmation
// that reacted to a rough day would be the app commenting on the person's health.
package com.endoapp.app.ui.progress

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.TextUnit
import com.endoapp.app.content.AffirmationCopy
import com.endoapp.app.content.Affirmations
import com.endoapp.app.content.AppStrings
import com.endoapp.app.content.DateFormats
import com.endoapp.app.content.ProgressCopy
import com.endoapp.app.designsystem.BloomChip
import com.endoapp.app.designsystem.EyebrowLabel
import com.endoapp.app.designsystem.LocalBloomColors
import com.endoapp.app.designsystem.bloomBody
import com.endoapp.app.designsystem.bloomButtonLabel
import com.endoapp.app.designsystem.bloomCard
import com.endoapp.app.designsystem.bloomChipLabel
import com.endoapp.app.designsystem.bloomH3
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.LoggingProgress
import com.endoapp.app.domain.MonthGrid
import java.time.LocalDate
import java.time.format.TextStyle

/** A text size in the dot's own measure: the circle has a fixed size, so its text must not grow out of it. */
@Composable
private fun Dp.asFixedText(share: Float): TextUnit = with(LocalDensity.current) { (this@asFixedText * share).toSp() }

/**
 * One day as a dot: a filled plum circle with a check mark and the day number when logged, a sunken
 * circle with the day number otherwise; a rose ring marks today. Decorative — the tappable parent
 * carries the spoken label and state.
 */
@Composable
fun DayDot(
    dayNumber: Int,
    logged: Boolean,
    isToday: Boolean,
    isFuture: Boolean,
    modifier: Modifier = Modifier,
    size: Dp = 36.dp,
) {
    val colors = LocalBloomColors.current
    Box(
        modifier = modifier
            .size(size + 6.dp)
            .then(if (isToday) Modifier.border(2.dp, colors.rose, CircleShape) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(size)
                .clip(CircleShape)
                .background(if (logged) colors.plumFill else colors.surfaceSunken),
            contentAlignment = Alignment.Center,
        ) {
            if (logged) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("✓", color = colors.onFill, fontSize = size.asFixedText(0.26f), lineHeight = size.asFixedText(0.3f), fontWeight = FontWeight.Bold)
                    Text("$dayNumber", color = colors.onFill, fontSize = size.asFixedText(0.3f), lineHeight = size.asFixedText(0.34f), fontWeight = FontWeight.SemiBold)
                }
            } else {
                Text(
                    "$dayNumber",
                    color = if (isFuture) colors.inkMuted.copy(alpha = 0.6f) else colors.inkSecondary,
                    fontSize = size.asFixedText(0.38f),
                    fontWeight = FontWeight.Medium,
                )
            }
        }
    }
}

/**
 * The last seven days, oldest first, each a tappable [DayDot] under its weekday letter. Tapping a day
 * opens it in the day editor. testTags `home.week.day.<0…6>` (6 = today).
 */
@Composable
fun WeekStrip(
    progress: LoggingProgress,
    today: LocalDate,
    onSelect: (LocalDate) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LocalBloomColors.current
    Row(modifier = modifier.fillMaxWidth()) {
        MonthGrid.lastSevenDays(today).forEachIndexed { index, day ->
            val logged = progress.isLogged(day)
            val isToday = day == today
            val label = DateFormats.weekdayMonthDayFull.format(day)
            val state = ProgressCopy.dayState(logged, isToday)
            Column(
                modifier = Modifier
                    .weight(1f)
                    .sizeIn(minHeight = 60.dp)
                    .clickable { onSelect(day) }
                    .testTag("home.week.day.$index")
                    .clearAndSetSemantics {
                        role = Role.Button
                        contentDescription = label
                        stateDescription = state
                        onClick { onSelect(day); true }
                    },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = day.dayOfWeek.getDisplayName(TextStyle.NARROW_STANDALONE, AppStrings.locale),
                    style = bloomChipLabel,
                    color = if (isToday) colors.plum else colors.inkMuted,
                )
                DayDot(dayNumber = day.dayOfMonth, logged = logged, isToday = isToday, isFuture = false, size = 34.dp)
            }
        }
    }
}

/**
 * "Your week" on Home: the week strip, the current run as a chip, whether today is logged, and the way
 * into the progress screen. No chip at a run of 0 — there is no "lost" state to show. Both rows wrap when
 * their two parts do not fit next to each other (large text, German).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun WeekCard(
    progress: LoggingProgress,
    today: LocalDate,
    onSelectDay: (LocalDate) -> Unit,
    onOpenProgress: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LocalBloomColors.current
    Column(
        modifier = modifier.bloomCard().testTag("home.week"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            EyebrowLabel(ProgressCopy.WEEK_TITLE)
            if (progress.currentStreak > 0) {
                BloomChip(
                    text = ProgressCopy.streakLine(progress.currentStreak),
                    modifier = Modifier.testTag("home.week.streak").semantics(mergeDescendants = true) {},
                )
            }
        }
        WeekStrip(progress = progress, today = today, onSelect = onSelectDay)
        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = if (progress.loggedToday) ProgressCopy.TODAY_DONE else ProgressCopy.TODAY_OPEN,
                style = bloomBody,
                color = colors.inkSecondary,
                modifier = Modifier.testTag("home.week.today"),
            )
            Text(
                text = "${ProgressCopy.OPEN_PROGRESS} ›",
                style = bloomButtonLabel,
                color = colors.plum,
                textAlign = TextAlign.End,
                modifier = Modifier
                    .sizeIn(minHeight = 48.dp)
                    .clickable(onClick = onOpenProgress)
                    .padding(vertical = 12.dp)
                    .testTag("home.week.openProgress")
                    .semantics { role = Role.Button; contentDescription = ProgressCopy.OPEN_PROGRESS },
            )
        }
    }
}

/** The companion's picture on a petal badge. Decorative: the tappable parent carries the label. */
@Composable
fun AvatarBadge(avatar: Avatar, modifier: Modifier = Modifier, size: Dp = 52.dp, dimmed: Boolean = false) {
    val colors = LocalBloomColors.current
    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(colors.petal)
            .border(1.dp, colors.petalLine, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Image(
            painter = painterResource(avatar.imageRes),
            contentDescription = null,
            colorFilter = if (dimmed) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) else null,
            modifier = Modifier.padding(size * 0.1f).alpha(if (dimmed) 0.5f else 1f),
        )
    }
}

/**
 * The daily affirmation card: one line, the same all day. "Show a different one" steps through the
 * list for this view only — nothing is stored, tomorrow shows tomorrow's line.
 */
@Composable
fun AffirmationCard(date: LocalDate, modifier: Modifier = Modifier) {
    val colors = LocalBloomColors.current
    var offset by rememberSaveable { mutableIntStateOf(0) }
    Column(
        modifier = modifier.bloomCard().testTag("home.affirmation"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            EyebrowLabel(AffirmationCopy.EYEBROW)
            Text("♡", style = bloomBody, color = colors.rose, modifier = Modifier.clearAndSetSemantics {})
        }
        Text(
            text = Affirmations.line(date, offset),
            style = bloomH3,
            color = colors.ink,
            modifier = Modifier.testTag("home.affirmation.text"),
        )
        Text(
            text = AffirmationCopy.SHOW_ANOTHER,
            style = bloomButtonLabel,
            color = colors.plum,
            modifier = Modifier
                .sizeIn(minHeight = 48.dp)
                .clickable { offset += 1 }
                .padding(vertical = 12.dp)
                .testTag("home.affirmation.next")
                .semantics { role = Role.Button },
        )
    }
}
