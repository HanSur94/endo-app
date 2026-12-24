// EndoApp (:app) — the Settings surface (ATRK-03 / ATRK-05, Plan 20-04). Reached from the Log-home gear
// via the intra-Log stack. Hosts, top-to-bottom:
//   1. a RESERVED reminders slot (an empty, clearly-marked composable for Plan 05 to fill — this file
//      imports NO notification / WorkManager / alarm API, keeping the reminder surface cleanly separable);
//   2. the manage-meds section (add + soft-archive);
//   3. a cycle-tracking-off toggle bound to the standing TreatmentState (suppressed / naturallyCycling);
//   4. a Privacy row opening the Phase-19 PrivacyPolicyScreen;
//   5. a destructive Withdraw-consent control (the graduated Phase-19 temp shell affordance) behind a
//      confirmation dialog that calls the real onWithdraw → ConsentStore.withdraw → the app re-gates.
//
// Out of scope this phase (UI-SPEC §1): NO Health Connect / iCloud / export sections.
package com.endoapp.app.ui.settings

import com.endoapp.app.terminology.Terminology
import com.endoapp.app.terminology.BleedingTerm
import com.endoapp.app.content.ProgressCopy
import androidx.compose.ui.semantics.heading
import com.endoapp.app.content.AffirmationCopy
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
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.endoapp.app.content.ExportImportCopy
import com.endoapp.app.content.ReportCopy
import com.endoapp.app.content.SettingsCopy
import com.endoapp.app.content.ShellCopy
import com.endoapp.app.content.WithdrawConsentCopy
import com.endoapp.app.data.entities.Medication
import com.endoapp.app.designsystem.LocalBloomColors
import com.endoapp.app.designsystem.bloomBody
import com.endoapp.app.designsystem.bloomButtonLabel
import com.endoapp.app.designsystem.bloomCard
import com.endoapp.app.designsystem.bloomH3
import com.endoapp.app.export.ExportImportViewModel
import com.endoapp.app.report.ui.ReportBuilderViewModel
import com.endoapp.app.health.HealthConnectController
import com.endoapp.app.health.ui.HealthConnectSection
import com.endoapp.app.reminders.ReminderController
import com.endoapp.app.ui.onboarding.PrivacyPolicyScreen
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.launch

/**
 * The Settings screen.
 *
 * @param onWithdraw the graduated withdraw-consent action → `ConsentStore.withdraw` (re-gates the app).
 * @param onBack pops Settings off the in-Log stack.
 * @param medications the live active saved-med list off the consent-gated repository.
 * @param onAddMedication / onArchiveMedication the consent-gated med write seams (add / soft-archive).
 * @param loadSuppressed reads the latest TreatmentState's suppressed flag for the toggle's initial value.
 * @param onSetSuppressed writes a fresh timestamped TreatmentState (latest wins) on toggle.
 * @param reminders the daily-reminder facade the reminders section drives (null when not yet wired /
 *   in isolation — the section then renders a default OFF state and stays inert).
 * @param healthConnect the Health Connect connect/import seam (null when not yet wired / in isolation —
 *   the connect section is then omitted entirely, keeping Settings inert; the exact reminders posture).
 * @param onConnectHealth the AVAILABLE happy-path callback the host wires to the Health Connect import
 *   screen (the composition-root wiring lands in Plan 05).
 * @param exportImport the encrypted export/import seam (null when not yet wired / in isolation — the
 *   "Your data" section is then omitted entirely, so the portability surface is unconstructible
 *   pre-consent by construction, T-23-10; the exact healthConnect null-guard posture).
 * @param onOpenExportImport opens the export/import screen (the host pushes the ExportImport route).
 * @param report the PDF report builder seam (null when not yet wired / in isolation — the "Export
 *   report" entry is then omitted entirely, so the report surface is unconstructible pre-consent by
 *   construction, T-24-11; the exact exportImport/healthConnect null-guard posture).
 * @param onOpenReport opens the report builder (the host pushes the Report route).
 * @param affirmationsEnabled the "Home screen" section's switch (null until loaded / when not wired — the
 *   section is then omitted, so it never shows a wrong state).
 * @param onOpenCompanions / onOpenProgress push the companion picker and the progress screen.
 * @param terminology how the app refers to things (null until loaded / when not wired — section omitted).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    onWithdraw: () -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    reminders: ReminderController? = null,
    healthConnect: HealthConnectController? = null,
    onConnectHealth: () -> Unit = {},
    exportImport: ExportImportViewModel? = null,
    onOpenExportImport: () -> Unit = {},
    report: ReportBuilderViewModel? = null,
    onOpenReport: () -> Unit = {},
    medications: Flow<List<Medication>> = emptyFlow(),
    onAddMedication: suspend (Medication) -> Unit = {},
    onArchiveMedication: suspend (Medication) -> Unit = {},
    loadSuppressed: suspend () -> Boolean = { false },
    onSetSuppressed: suspend (Boolean) -> Unit = {},
    affirmationsEnabled: Boolean? = null,
    onSetAffirmationsEnabled: suspend (Boolean) -> Unit = {},
    onOpenCompanions: () -> Unit = {},
    onOpenProgress: () -> Unit = {},
    terminology: Terminology? = null,
    onSetBleedingTerm: suspend (BleedingTerm) -> Unit = {},
    onSetPronouns: suspend (String) -> Unit = {},
    onSetDisplayName: suspend (String) -> Unit = {},
) {
    val colors = LocalBloomColors.current
    val scope = rememberCoroutineScope()
    val meds by medications.collectAsState(initial = emptyList())

    var suppressed by remember { mutableStateOf(false) }
    var showPrivacy by remember { mutableStateOf(false) }
    var showWithdraw by remember { mutableStateOf(false) }

    // Read the standing treatment state once so the toggle reflects the persisted suppression.
    LaunchedEffect(Unit) { suppressed = loadSuppressed() }

    Scaffold(
        modifier = modifier.testTag("log.route.settings"),
        contentWindowInsets = WindowInsets.systemBars,
        topBar = {
            TopAppBar(
                title = { Text(SettingsCopy.TITLE, style = bloomH3, color = colors.ink) },
                navigationIcon = {
                    IconButton(
                        onClick = onBack,
                        modifier = Modifier
                            .testTag("settings.back")
                            .semantics { contentDescription = SettingsCopy.CANCEL },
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
            // (0) How the app refers to things — first, as on iOS.
            if (terminology != null) {
                TerminologySection(
                    terminology = terminology,
                    onSetBleedingTerm = { scope.launch { onSetBleedingTerm(it) } },
                    onSetPronouns = { scope.launch { onSetPronouns(it) } },
                    onSetDisplayName = { scope.launch { onSetDisplayName(it) } },
                )
            }

            // (1) Reminders — the daily check-in reminder (Plan 05). The ONLY UI touch point of the
            // reminders package; the master toggle is the sole JIT POST_NOTIFICATIONS request site.
            RemindersSection(controller = reminders)

            // (2) Manage meds.
            ManageMedsSection(
                medications = meds,
                onAddMedication = { med -> scope.launch { onAddMedication(med) } },
                onArchiveMedication = { med -> scope.launch { onArchiveMedication(med) } },
            )

            // (3) Cycle tracking off (treatment / suppression state).
            CycleOffCard(
                on = suppressed,
                onToggle = { next ->
                    suppressed = next
                    scope.launch {
                        onSetSuppressed(next)
                        // Persist a fresh timestamped TreatmentState (latest wins) via the seam below.
                    }
                },
            )

            // (3a) Home screen — the affirmation switch and the ways to the companion picker and the
            // progress screen. Omitted until the preferences have loaded (and when they are not wired),
            // so the switch never shows a wrong state.
            if (affirmationsEnabled != null) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = SettingsCopy.HOME_SECTION,
                        style = bloomH3,
                        color = colors.ink,
                        modifier = Modifier.semantics { heading() },
                    )
                    AffirmationCard(
                        on = affirmationsEnabled,
                        onToggle = { next -> scope.launch { onSetAffirmationsEnabled(next) } },
                    )
                    SettingsRow(ProgressCopy.CHOOSE_AVATAR, testTag = "settings.companions", onClick = onOpenCompanions)
                    SettingsRow(ProgressCopy.SCREEN_TITLE, testTag = "settings.progress", onClick = onOpenProgress)
                }
            }

            // (3b) Connect Health data — the availability-gated Health Connect entry (Plan 04). Omitted
            // entirely when no controller is threaded (isolation / not yet wired), so Settings stays
            // inert; NEVER gates manual logging in any availability state.
            if (healthConnect != null) {
                HealthConnectSection(controller = healthConnect, onConnect = onConnectHealth)
            }

            // (3c) Your data — the deliberate encrypted export/import surface (Phase 23). Omitted
            // entirely when no seam is threaded (isolation / not yet wired / pre-consent), so the
            // portability surface is unconstructible pre-consent by construction (T-23-10) and Settings
            // stays inert. Both entries open the same combined export/import screen.
            if (exportImport != null) {
                YourDataSection(onOpen = onOpenExportImport)
            }

            // (3d) Export report — the doctor-ready PDF report builder (Phase 24). Omitted entirely when
            // no seam is threaded (isolation / not yet wired / pre-consent), so the report surface is
            // unconstructible pre-consent by construction (T-24-11) and Settings stays inert.
            if (report != null) {
                ExportReportSection(onOpen = onOpenReport)
            }

            // (4) Privacy → the Phase-19 PrivacyPolicyScreen.
            SettingsRow(label = SettingsCopy.PRIVACY, testTag = "settings.privacy") { showPrivacy = true }

            // (5) Withdraw consent (destructive; graduated from the Phase-19 temp shell affordance).
            WithdrawCard { showWithdraw = true }
        }
    }

    if (showWithdraw) {
        AlertDialog(
            onDismissRequest = { showWithdraw = false },
            modifier = Modifier.testTag("settings.withdrawDialog"),
            title = { Text(WithdrawConsentCopy.TITLE, style = bloomH3, color = colors.ink) },
            text = { Text(WithdrawConsentCopy.BODY, style = bloomBody, color = colors.inkSecondary) },
            confirmButton = {
                TextButton(
                    onClick = {
                        showWithdraw = false
                        onWithdraw()
                    },
                    modifier = Modifier.testTag("settings.withdrawConfirm"),
                ) { Text(ShellCopy.WITHDRAW, style = bloomButtonLabel, color = colors.rose) }
            },
            dismissButton = {
                TextButton(
                    onClick = { showWithdraw = false },
                    modifier = Modifier.testTag("settings.withdrawCancel"),
                ) { Text(WithdrawConsentCopy.KEEP, style = bloomButtonLabel, color = colors.inkMuted) }
            },
            containerColor = colors.card,
        )
    }

    // The Privacy policy overlay — composed in the SAME composition (it owns its own back handler),
    // drawing over Settings until dismissed.
    if (showPrivacy) {
        Box(modifier = Modifier.fillMaxSize()) {
            PrivacyPolicyScreen(onDismiss = { showPrivacy = false })
        }
    }
}

/** The cycle-tracking-off card — a `Role.Switch` bound to the suppression state + the honest footer. */
@Composable
private fun CycleOffCard(on: Boolean, onToggle: (Boolean) -> Unit) {
    val colors = LocalBloomColors.current
    Column(
        modifier = Modifier.fillMaxWidth().bloomCard(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().sizeIn(minHeight = 48.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(text = SettingsCopy.CYCLE_OFF, style = bloomBody, color = colors.ink, modifier = Modifier.weight(1f))
            Switch(
                checked = on,
                onCheckedChange = onToggle,
                modifier = Modifier
                    .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                    .testTag("settings.cycleOff")
                    .semantics { role = Role.Switch; contentDescription = SettingsCopy.CYCLE_OFF },
                colors = SwitchDefaults.colors(
                    checkedThumbColor = colors.onFill,
                    checkedTrackColor = colors.plumFill,
                ),
            )
        }
        Text(text = SettingsCopy.CYCLE_OFF_FOOTER, style = bloomBody, color = colors.inkSecondary)
    }
}

/** The daily-affirmation card — a `Role.Switch` for the Home card + what it does. */
@Composable
private fun AffirmationCard(on: Boolean, onToggle: (Boolean) -> Unit) {
    val colors = LocalBloomColors.current
    Column(
        modifier = Modifier.fillMaxWidth().bloomCard(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().sizeIn(minHeight = 48.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(text = AffirmationCopy.SETTINGS_TOGGLE, style = bloomBody, color = colors.ink, modifier = Modifier.weight(1f))
            Switch(
                checked = on,
                onCheckedChange = onToggle,
                modifier = Modifier
                    .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                    .testTag("settings.affirmations")
                    .semantics { role = Role.Switch; contentDescription = AffirmationCopy.SETTINGS_TOGGLE },
                colors = SwitchDefaults.colors(
                    checkedThumbColor = colors.onFill,
                    checkedTrackColor = colors.plumFill,
                ),
            )
        }
        Text(text = AffirmationCopy.SETTINGS_FOOTER, style = bloomBody, color = colors.inkSecondary)
    }
}

/**
 * The "Your data" section — the export + import entries opening the combined export/import screen. A
 * passive pair of Bloom rows; both navigate via [onOpen]. Rendered only when the export/import seam is
 * threaded (Consented arm), so the portability surface is unconstructible pre-consent (T-23-10).
 */
@Composable
private fun YourDataSection(onOpen: () -> Unit) {
    val colors = LocalBloomColors.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = ExportImportCopy.SECTION_HEADER,
            style = bloomH3,
            color = colors.ink,
            modifier = Modifier.testTag("settings.yourData"),
        )
        SettingsRow(label = ExportImportCopy.EXPORT_LABEL, testTag = "settings.export", onClick = onOpen)
        SettingsRow(label = ExportImportCopy.IMPORT_LABEL, testTag = "settings.import", onClick = onOpen)
    }
}

/**
 * The "Export report" section — the doctor-ready PDF report entry + the honest on-device footer. A
 * passive Bloom row navigating via [onOpen]. Rendered only when the report seam is threaded (Consented
 * arm), so the report surface is unconstructible pre-consent (T-24-11).
 */
@Composable
private fun ExportReportSection(onOpen: () -> Unit) {
    val colors = LocalBloomColors.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SettingsRow(label = ReportCopy.SETTINGS_ENTRY_LABEL, testTag = "settings.report", onClick = onOpen)
        Text(text = ReportCopy.SETTINGS_ENTRY_FOOTER, style = bloomBody, color = colors.inkSecondary)
    }
}

/** A generic tappable Settings row (Privacy) — a ≥48dp `Role.Button` label + a trailing chevron. */
@Composable
private fun SettingsRow(label: String, testTag: String, onClick: () -> Unit) {
    val colors = LocalBloomColors.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .bloomCard()
            .sizeIn(minHeight = 48.dp)
            .clickable(onClick = onClick)
            .testTag(testTag)
            .semantics { role = Role.Button; contentDescription = label },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(text = label, style = bloomBody, color = colors.ink)
        Text(text = "›", style = bloomH3, color = colors.inkMuted)
    }
}

/** The destructive withdraw-consent card — opens the confirmation dialog. */
@Composable
private fun WithdrawCard(onClick: () -> Unit) {
    val colors = LocalBloomColors.current
    Text(
        text = ShellCopy.WITHDRAW,
        style = bloomButtonLabel,
        color = colors.rose,
        modifier = Modifier
            .fillMaxWidth()
            .bloomCard()
            .sizeIn(minHeight = 48.dp)
            .clickable(onClick = onClick)
            .testTag("settings.withdraw")
            .semantics { role = Role.Button; contentDescription = ShellCopy.WITHDRAW },
    )
}
