// EndoApp (:app) — the companion picker. Compose port of the iOS `AvatarPickerView`: every companion
// in ladder order; an unlocked one can be chosen, a locked one shows what it takes and how far along
// that is. Nothing here is a reward to lose: requirements only use figures that never go down by not
// logging.
package com.endoapp.app.ui.progress

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.endoapp.app.content.AvatarCopy
import com.endoapp.app.content.SettingsCopy
import com.endoapp.app.designsystem.LocalBloomColors
import com.endoapp.app.designsystem.bloomBody
import com.endoapp.app.designsystem.bloomChipLabel
import com.endoapp.app.designsystem.bloomH3
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.LoggingProgress

/**
 * @param current the companion shown right now (already resolved: never a locked one).
 * @param onSelect choose an unlocked companion.
 * @param onSeen called with the number of unlocked companions once the picker is on screen, so the
 *   "New companion" hint on Home goes away.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AvatarPickerScreen(
    progress: LoggingProgress,
    current: Avatar,
    onSelect: (Avatar) -> Unit,
    onSeen: (Int) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LocalBloomColors.current
    val unlockedCount = Avatar.unlocked(progress).size
    LaunchedEffect(unlockedCount) { onSeen(unlockedCount) }

    Scaffold(
        modifier = modifier.testTag("log.route.companions"),
        contentWindowInsets = WindowInsets.systemBars,
        topBar = {
            TopAppBar(
                title = { Text(AvatarCopy.PICKER_TITLE, style = bloomH3, color = colors.ink) },
                navigationIcon = {
                    IconButton(
                        onClick = onBack,
                        modifier = Modifier.testTag("companions.back").semantics { contentDescription = SettingsCopy.CANCEL },
                    ) { Text("←", style = bloomH3, color = colors.ink) }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = colors.canvas),
            )
        },
        containerColor = colors.canvas,
    ) { innerPadding ->
        LazyVerticalGrid(
            columns = GridCells.Adaptive(minSize = 100.dp),
            modifier = Modifier.fillMaxSize().padding(innerPadding).testTag("companions.grid"),
            contentPadding = PaddingValues(horizontal = 20.dp, vertical = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item(span = { GridItemSpan(maxLineSpan) }) {
                Text(AvatarCopy.INTRO, style = bloomBody, color = colors.inkSecondary, modifier = Modifier.testTag("companions.intro"))
            }
            items(Avatar.entries, key = { it.raw }) { avatar ->
                CompanionCell(avatar = avatar, progress = progress, isSelected = avatar == current, onSelect = onSelect)
            }
        }
    }
}

@Composable
private fun CompanionCell(avatar: Avatar, progress: LoggingProgress, isSelected: Boolean, onSelect: (Avatar) -> Unit) {
    val colors = LocalBloomColors.current
    val unlocked = avatar.isUnlocked(progress)
    val name = AvatarCopy.name(avatar)
    val requirement = AvatarCopy.requirementText(avatar)
    val count = if (unlocked) null else avatar.progressCount(progress)?.let { (reached, needed) -> AvatarCopy.progress(reached, needed) }
    // What is shown under the name: "selected", or what it takes (and how far along that is).
    val caption = when {
        isSelected -> AvatarCopy.SELECTED
        count != null -> "$requirement · $count"
        else -> requirement
    }
    val spoken = when {
        isSelected -> AvatarCopy.SELECTED
        !unlocked -> "${AvatarCopy.LOCKED}, $caption"
        else -> requirement
    }
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .sizeIn(minHeight = 48.dp)
            .then(if (isSelected) Modifier.border(2.dp, colors.plum, shape) else Modifier.border(1.dp, colors.strokeSubtle, shape))
            .clickable(enabled = unlocked) { onSelect(avatar) }
            .padding(10.dp)
            .testTag("companions.cell.${avatar.raw}")
            .clearAndSetSemantics {
                role = Role.Button
                contentDescription = name
                stateDescription = spoken
                selected = isSelected
                if (unlocked) onClick { onSelect(avatar); true } else disabled()
            },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        AvatarBadge(avatar = avatar, size = 72.dp, dimmed = !unlocked)
        Text(name, style = bloomBody, color = if (unlocked) colors.ink else colors.inkSecondary, textAlign = TextAlign.Center)
        Text(caption, style = bloomChipLabel, color = if (isSelected) colors.plum else colors.inkSecondary, textAlign = TextAlign.Center)
    }
}
