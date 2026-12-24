// EndoApp (:app) — the Settings section "How Endo-App refers to things" (iOS `SettingsView`): the word for
// bleeding, and an optional pronoun and display name. Every field is optional; nothing is asked anywhere else.
package com.endoapp.app.ui.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.endoapp.app.content.TerminologyCopy
import com.endoapp.app.designsystem.LocalBloomColors
import com.endoapp.app.designsystem.bloomCard
import com.endoapp.app.designsystem.bloomH3
import com.endoapp.app.terminology.BleedingTerm
import com.endoapp.app.terminology.Terminology
import com.endoapp.app.terminology.TerminologySettings
import com.endoapp.app.ui.tracking.SingleSelectRow

@Composable
internal fun TerminologySection(
    terminology: Terminology,
    onSetBleedingTerm: (BleedingTerm) -> Unit,
    onSetPronouns: (String) -> Unit,
    onSetDisplayName: (String) -> Unit,
) {
    val colors = LocalBloomColors.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = TerminologyCopy.SECTION,
            style = bloomH3,
            color = colors.ink,
            modifier = Modifier.testTag("settings.terminology").semantics { heading() },
        )
        Column(modifier = Modifier.fillMaxWidth().bloomCard(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.selectableGroup()) {
                BleedingTerm.entries.forEach { term ->
                    SingleSelectRow(
                        label = TerminologyCopy.title(term),
                        selected = terminology.bleedingTerm == term,
                        onClick = { onSetBleedingTerm(term) },
                        testTag = "settings.terminology.${term.raw}",
                    )
                }
            }
            OptionalTextField(
                stored = terminology.pronouns,
                label = TerminologyCopy.PRONOUNS,
                capitalization = KeyboardCapitalization.None,
                imeAction = ImeAction.Next,
                testTag = "settings.terminology.pronouns",
                onChange = onSetPronouns,
            )
            OptionalTextField(
                stored = terminology.displayName,
                label = TerminologyCopy.DISPLAY_NAME,
                capitalization = KeyboardCapitalization.Words,
                imeAction = ImeAction.Done,
                testTag = "settings.terminology.displayName",
                onChange = onSetDisplayName,
            )
        }
    }
}

/**
 * One free-text field, saved as it is typed. The field keeps its own text: showing the stored value while
 * a write is still running would put the cursor and the letters back by one.
 */
@Composable
private fun OptionalTextField(
    stored: String?,
    label: String,
    capitalization: KeyboardCapitalization,
    imeAction: ImeAction,
    testTag: String,
    onChange: (String) -> Unit,
) {
    var text by rememberSaveable { mutableStateOf(stored.orEmpty()) }
    OutlinedTextField(
        value = text,
        onValueChange = {
            text = TerminologySettings.bounded(it)
            onChange(text)
        },
        label = { Text(label) },
        singleLine = true,
        keyboardOptions = KeyboardOptions(capitalization = capitalization, imeAction = imeAction),
        modifier = Modifier.fillMaxWidth().sizeIn(minHeight = 48.dp).testTag(testTag),
    )
}
