// Requirement: D-04 (withdraw consent in Settings) + D-07 (optional terminology/identity
// customization) + ONBD-04 (privacy reachable from Settings).
//
// Reachable from the main shell. It lets the user:
//   (a) withdraw consent — with a plain explanation of what withdrawal means — which re-gates the
//       app (the `@Observable` ConsentStore flips `state`, so `AppGate` re-routes to onboarding);
//   (b) customize terminology (bleeding term), pronouns, and display name (D-07, optional, never a
//       forced wall);
//   (c) open the offline privacy policy.
//   (d) opt into gentle daily reminders (CHCK-02, D-17..21) and manage saved meds (D-06).
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(\.consentStore) private var consent
    @Environment(\.terminologyStore) private var terminologyStore
    @Environment(\.modelContext) private var modelContext
    // The notification-scheduling seam (CHCK-02, D-17). Driven ONLY from the reminders enable/edit
    // handlers below — never at view init / onAppear, so permission stays just-in-time (D-20).
    @Environment(\.notificationScheduler) private var notificationScheduler
    // The account-availability seam (DATA-02, injected by 04-01). Read-only — drives the subtle,
    // non-blocking "iCloud sync: On/Off" line below (D-12). Never surfaces the token/account id.
    @Environment(\.accountAvailability) private var accountAvailability
    // The HealthKit import service (DATA-05, injected by 09-03). Drives the "Refresh from Health" action
    // (D-10): pulls new/changed samples across granted domains then relies on the service's dataChanged()
    // recompute (D-12). The connect/rationale UX is owned by HealthConnectSection below.
    @Environment(\.healthImportService) private var healthImportService

    @State private var showingWithdrawConfirmation = false
    // Your data (issue #31): CSV export and erase-all.
    @State private var csvExport: CSVExportFile?
    @State private var showingEraseConfirmation = false
    @State private var eraseFailed = false
    // Encrypted backup, same file format as the Android app (issue #31).
    @State private var showingBackupExport = false
    @State private var showingBackupFilePicker = false
    @State private var pickedBackup: PickedBackup?
    @State private var backupFileUnreadable = false
    @Environment(\.insightsCoordinator) private var insightsCoordinator

    /// The Home affirmation card switch (quick 261212-dar). Device-local display preference.
    @AppStorage(AffirmationCopy.enabledKey) private var affirmationsEnabled = true

    // Local editable copies of the free-text fields, committed back to the store on change.
    @State private var displayName: String = ""
    @State private var pronouns: String = ""
    // Suppressed / no-cycle mode (CYCL-03, D-09) — reflects the latest TreatmentState.
    @State private var suppressed = false

    // MARK: - Reminders (CHCK-02) + manage-meds (D-06) state

    /// The UserDefaults-backed reminder config (CHCK-02). Default OFF (D-18). Editing it here re-arms
    /// the scheduler idempotently.
    @State private var reminders = ReminderSettings()
    /// The live notification-permission status, refreshed on appear / after the JIT request. Drives the
    /// denied-state UI (D-20). `nil` until first queried.
    @State private var authStatus: UNAuthorizationStatus = .notDetermined

    /// The active (non-archived) saved medications, loaded from the Repository (D-06).
    @State private var savedMeds: [SchemaV1.Medication] = []
    /// The add-medication sheet + its bounded free-text drafts.
    @State private var showingAddMed = false
    @State private var newMedName = ""
    @State private var newMedNote = ""
    /// The medication pending soft-archive confirmation (drives the destructive `.confirmationDialog`).
    @State private var medPendingRemoval: SchemaV1.Medication?

    var body: some View {
        // No own NavigationStack — pushed onto the shell's stack (HomeView's NavigationStack).
        Form {
                // (b) Terminology customization (D-07).
                Section("How OpenEndo refers to things") {
                    Picker("Bleeding", selection: bleedingTermBinding) {
                        ForEach(TerminologyPreference.BleedingTerm.allCases, id: \.self) { term in
                            Text(AppLanguage.asTitle(term.noun)).tag(term)
                        }
                    }
                    TextField("Pronouns (optional)", text: $pronouns)
                        .textInputAutocapitalization(.never)
                    TextField("Display name (optional)", text: $displayName)
                }

                remindersSection

                // Home-screen display preferences (quick 261212-dar): the daily affirmation card and
                // the companion avatar. Device-local `UserDefaults`, not health data.
                Section {
                    Toggle(AffirmationCopy.settingsToggle, isOn: $affirmationsEnabled)
                        .accessibilityIdentifier("settings.affirmations.toggle")
                    NavigationLink(ProgressCopy.chooseAvatar) {
                        AvatarPickerView()
                    }
                    .accessibilityIdentifier("settings.avatar.entry")
                    NavigationLink(ProgressCopy.screenTitle) {
                        LoggingProgressView()
                    }
                    .accessibilityIdentifier("settings.progress.entry")
                } header: {
                    Text("Home screen")
                } footer: {
                    Text(AffirmationCopy.settingsFooter)
                }

                manageMedsSection

                // Suppressed / no-cycle mode (CYCL-03, D-09). When on, the home cycle summary shows
                // NOTHING cycle-related — the app stays fully useful for symptom + bleeding logging.
                Section {
                    Toggle(isOn: suppressedBinding) {
                        Text("Cycle tracking is off")
                    }
                    .accessibilityIdentifier("settings.suppressedToggle")
                } footer: {
                    Text("""
                        Turn this on if you don't have a cycle right now — for example on continuous \
                        treatment. OpenEndo stops showing any cycle estimate, and you can still log \
                        symptoms and bleeding as usual.
                        """)
                }

                // Connect Apple Health (D-07): a passive connect affordance + a "Refresh from Health"
                // action. No launch mega-prompt (D-05 anti-pattern) — the contextual affordance lives here
                // and the rationale (D-06) precedes any system sheet. Health import data is read-only and
                // optional; the section footer states that plainly (D-08).
                Section {
                    HealthConnectSection()

                    Button {
                        refreshFromHealth()
                    } label: {
                        Label(HealthConnectCopy.refreshButton, systemImage: "arrow.clockwise")
                    }
                    .accessibilityIdentifier("settings.health.refresh")
                } header: {
                    Text(HealthConnectCopy.sectionTitle)
                } footer: {
                    Text(HealthConnectCopy.sectionFooter)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // iCloud sync status (D-12). A subtle, NON-blocking read of the account seam —
                // no spinner, no toggle, no conflict UI. Just "On" when an iCloud account is
                // available, "Off" otherwise (everything then stays on-device).
                Section {
                    HStack {
                        Label("iCloud sync", systemImage: "icloud")
                        Spacer()
                        Text(
                            accountAvailability.isICloudAvailable
                                ? String(localized: "On") : String(localized: "Off")
                        )
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("settings.sync.status")
                    }
                } footer: {
                    Text("""
                        OpenEndo syncs only to your own private iCloud — no third party, no account. \
                        When iCloud is off, everything stays on this device.
                        """)
                }

                // Export report (RPRT-01/RPRT-03, D-07): the doctor-ready PDF builder. Placed near Privacy
                // (above it) so it stays ABOVE the destructive withdraw button — the new Section must not
                // push the withdraw button below the fold (the 03-03 ConsentFlowUITests regression lesson).
                Section {
                    NavigationLink {
                        ReportBuilderView()
                    } label: {
                        Label(ReportCopy.settingsEntryLabel, systemImage: "doc.text")
                    }
                    .accessibilityIdentifier("settings.report.entry")
                } footer: {
                    Text(ReportCopy.settingsEntryFooter)
                        .fixedSize(horizontal: false, vertical: true)
                }

                yourDataSection

                // (c) Privacy reachable from Settings (ONBD-04).
                Section {
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        Label("Privacy", systemImage: "lock.shield")
                    }
                }

                // (a) Withdraw consent (D-04).
                Section {
                    Button(role: .destructive) {
                        showingWithdrawConfirmation = true
                    } label: {
                        Text("Withdraw consent")
                    }
                    .accessibilityIdentifier("settings.withdrawButton")
                } footer: {
                    Text("""
                        Withdrawing your consent returns the app to the welcome screen and stops \
                        any further processing of your health data. Reminders are turned off. \
                        Anything you have already logged stays on your device, and in your iCloud \
                        if sync is on, until you erase it; you can give consent again at any time.
                        """)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .tint(Color.plum)
            .navigationTitle("Settings")
            .onAppear {
                displayName = terminologyStore.preference.displayName ?? ""
                pronouns = terminologyStore.preference.pronouns ?? ""
                suppressed = (try? SwiftDataRepository(context: modelContext).isSuppressed()) ?? false
                reloadMeds()
                // Reading the CURRENT status is a passive query (no prompt) — only `requestAuthorization`
                // shows the system alert, and that is gated behind the enable handler (D-20).
                Task { authStatus = await notificationScheduler.authorizationStatus() }
            }
            .onChange(of: displayName) { _, newValue in commitFreeText(displayName: newValue, pronouns: pronouns) }
            .onChange(of: pronouns) { _, newValue in commitFreeText(displayName: displayName, pronouns: newValue) }
            .confirmationDialog(
                "Erase all data?",
                isPresented: $showingEraseConfirmation,
                titleVisibility: .visible
            ) {
                Button("Erase everything", role: .destructive) { eraseAllData() }
                Button("Keep my data", role: .cancel) {}
            } message: {
                Text("""
                    This deletes every entry, saved medication and imported Health record from this \
                    device. If iCloud sync is on, they are deleted from your iCloud and your other \
                    devices too. This cannot be undone.
                    """)
            }
            .sheet(isPresented: $showingBackupExport) {
                NavigationStack { BackupExportSheet() }
            }
            .sheet(item: $pickedBackup) { picked in
                NavigationStack {
                    BackupImportSheet(fileData: picked.data) {
                        suppressed = (try? SwiftDataRepository(context: modelContext).isSuppressed()) ?? false
                        csvExport = nil
                        reloadMeds()
                        insightsCoordinator.dataChanged()
                    }
                }
            }
            .fileImporter(isPresented: $showingBackupFilePicker, allowedContentTypes: [.data]) { result in
                readPickedBackup(result)
            }
            .alert(BackupCopy.unreadable, isPresented: $backupFileUnreadable) {
                Button("Close", role: .cancel) {}
            }
            .alert("Your data could not be erased", isPresented: $eraseFailed) {
                Button("Close", role: .cancel) {}
            } message: {
                Text("Nothing was deleted.")
            }
            .confirmationDialog(
                "Withdraw consent?",
                isPresented: $showingWithdrawConfirmation,
                titleVisibility: .visible
            ) {
                Button("Withdraw consent", role: .destructive) {
                    // Re-gates the app (D-04): AppGate re-routes to onboarding on the state change.
                    withdrawConsent(erasing: false)
                }
                Button("Withdraw and erase all data", role: .destructive) {
                    withdrawConsent(erasing: true)
                }
                .accessibilityIdentifier("settings.withdrawAndErase")
                Button("Keep consent", role: .cancel) {}
            } message: {
                Text("""
                    You'll return to the welcome screen, reminders are turned off and the app will \
                    stop processing your health data. Your existing entries stay on your device, \
                    and in your iCloud if sync is on, until you erase them.
                    """)
            }
            // Add-medication entry (D-06). Free-text bounded at the Repository seam on commit.
            .sheet(isPresented: $showingAddMed) { addMedSheet }
            // Destructive remove-med confirmation (D-06). Soft-archive only — never a hard delete.
            .confirmationDialog(
                "Remove this medication?",
                isPresented: Binding(
                    get: { medPendingRemoval != nil },
                    set: { if !$0 { medPendingRemoval = nil } }
                ),
                titleVisibility: .visible,
                presenting: medPendingRemoval
            ) { med in
                Button("Remove", role: .destructive) { removeMed(med) }
                Button("Cancel", role: .cancel) { medPendingRemoval = nil }
            } message: { _ in
                Text("""
                    This stops it from appearing in your daily check-in. \
                    Days you already logged it as taken are not changed.
                    """)
            }
    }

    // MARK: - Reminders section (CHCK-02, D-17..21)

    @ViewBuilder
    // MARK: - Your data (issue #31)

    private var yourDataSection: some View {
        Section {
            Button {
                showingBackupExport = true
            } label: {
                Label(BackupCopy.create, systemImage: "lock.doc")
            }
            .accessibilityIdentifier("settings.data.backup")
            Button {
                showingBackupFilePicker = true
            } label: {
                Label(BackupCopy.restore, systemImage: "arrow.down.doc")
            }
            .accessibilityIdentifier("settings.data.restore")
            if let csvExport {
                ShareLink(item: csvExport, preview: SharePreview(csvExport.fileName)) {
                    Label("Share CSV file", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("settings.data.shareCSV")
            } else {
                Button {
                    prepareCSVExport()
                } label: {
                    Label("Export as CSV", systemImage: "tablecells")
                }
                .accessibilityIdentifier("settings.data.exportCSV")
            }
            Button(role: .destructive) {
                showingEraseConfirmation = true
            } label: {
                Text("Erase all data")
            }
            .accessibilityIdentifier("settings.data.eraseAll")
        } header: {
            Text("Your data")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(BackupCopy.footer)
                Text("The CSV file holds what you logged yourself, one row per day, and is not encrypted. Anyone who gets the file can read it.")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Build the CSV in memory; the share link then replaces the button. Nothing leaves the app until
    /// the user picks a destination in the system share sheet.
    private func prepareCSVExport() {
        guard let text = try? DataExportCSV.make(context: modelContext) else { return }
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        csvExport = CSVExportFile(text: text, fileName: "openendo-\(stamp).csv")
    }

    /// Read the file the user picked (at most 64 MB) and open the passphrase sheet for it.
    private func readPickedBackup(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= 64 * 1024 * 1024, let data = try? Data(contentsOf: url), !data.isEmpty else {
            backupFileUnreadable = true
            return
        }
        pickedBackup = PickedBackup(data: data)
    }

    /// Withdraw consent (issue #34): reminders stop with it, and the entries can be erased in the same
    /// step. If erasing fails the consent stays, so the user is not sent to the welcome screen with
    /// data they asked to remove still there.
    private func withdrawConsent(erasing: Bool) {
        if erasing {
            guard eraseAllData() else { return }
        }
        reminders.enabled = false
        let scheduler = notificationScheduler
        Task { await scheduler.cancelAll() }
        consent.withdraw()
    }

    @discardableResult
    private func eraseAllData() -> Bool {
        do {
            try SwiftDataRepository(context: modelContext).eraseAllData()
        } catch {
            eraseFailed = true
            return false
        }
        // Forget the Health import position too, so turning the import on again starts from scratch.
        let anchors = HealthAnchorStore()
        for domain in HealthDomain.allCases { anchors.setAnchor(nil, for: domain) }
        csvExport = nil
        suppressed = false
        reloadMeds()
        insightsCoordinator.dataChanged()
        return true
    }

    private var remindersSection: some View {
        Section {
            Toggle(isOn: reminderEnabledBinding) {
                Text("Daily reminders")
            }
            .accessibilityIdentifier("settings.reminders.masterToggle")

            // Only when enabled AND permitted do we expose the time/quiet-hours editors.
            if reminders.enabled && authStatus != .denied {
                ForEach(reminders.times) { time in
                    DatePicker(
                        "Reminder time",
                        selection: reminderTimeBinding(time.id),
                        displayedComponents: .hourAndMinute
                    )
                    .accessibilityIdentifier("settings.reminders.timeRow.\(time.id.uuidString)")
                    // A time inside the quiet hours is never sent; say so instead of staying silent.
                    if isInQuietHours(time.components, quietHours: reminders.quietHours) {
                        Text("This time is inside your quiet hours, so no reminder is sent then.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("settings.reminders.quietNote.\(time.id.uuidString)")
                    }
                }
                .onDelete { offsets in
                    reminders.times.remove(atOffsets: offsets)
                    rearmReminders()
                }

                Button {
                    addReminderTime()
                } label: {
                    Label("Add a time", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("settings.reminders.addTime")

                // Quiet hours are opt-in and CLEARABLE (WR-02): the toggle sets a sensible default
                // window (22:00–07:00) when ON and back to `nil` when OFF — never a fabricated
                // zero-width/inverted window. The start/end editors appear only when configured.
                Toggle(isOn: quietHoursEnabledBinding) {
                    Text("Quiet hours")
                }
                .accessibilityIdentifier("settings.reminders.quietHoursToggle")

                if reminders.quietHours != nil {
                    DatePicker(
                        "Quiet hours start",
                        selection: quietHoursStartBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .accessibilityIdentifier("settings.reminders.quietHoursStart")

                    DatePicker(
                        "Quiet hours end",
                        selection: quietHoursEndBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .accessibilityIdentifier("settings.reminders.quietHoursEnd")
                }
            }

            // Denied-state (D-20): non-nagging line + a path to Settings.app. The app stays usable.
            if authStatus == .denied {
                Text("Notifications are turned off for OpenEndo. You can turn them on anytime in Settings.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.reminders.deniedState")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .accessibilityIdentifier("settings.reminders.openSettings")
            }
        } header: {
            Text("Reminders")
        } footer: {
            // WR-03: the footer must reflect the ACTUAL enabled state — never tell an enabled user
            // "Reminders are off."
            Text(remindersFooterText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The reminders-section footer copy, reflecting the current enabled state (WR-03).
    private var remindersFooterText: String {
        if reminders.enabled && authStatus != .denied {
            return String(localized: """
                Reminders are on. We'll send a gentle nudge to check in — always respecting your \
                quiet hours.
                """)
        } else {
            return String(localized: """
                Reminders are off. If you'd like a gentle nudge to check in, you can turn them on \
                above — they always respect your quiet hours.
                """)
        }
    }

    // MARK: - Manage-meds section (D-06 / LIFE-03)

    @ViewBuilder
    private var manageMedsSection: some View {
        Section {
            if savedMeds.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No medications saved yet.")
                        .font(.headline)
                    Text("""
                        Add the medications you want to keep track of in Settings, and they'll \
                        appear here to tick off each day.
                        """)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(savedMeds, id: \.id) { med in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(med.name ?? String(localized: "medication.unnamed", defaultValue: "Medication"))
                            if let note = med.note, !note.isEmpty {
                                Text(note)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            medPendingRemoval = med
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .tint(.red)
                        .accessibilityLabel("Remove")
                        .accessibilityIdentifier("settings.meds.remove.\(med.id.uuidString)")
                    }
                    .accessibilityIdentifier("settings.meds.row.\(med.id.uuidString)")
                }
            }

            Button {
                newMedName = ""
                newMedNote = ""
                showingAddMed = true
            } label: {
                Label("Add a medication", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("settings.meds.add")
        } header: {
            Text("Manage meds")
        }
    }

    @ViewBuilder
    private var addMedSheet: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $newMedName)
                TextField("Type or note (optional)", text: $newMedNote, axis: .vertical)
            }
            .navigationTitle("Add a medication")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingAddMed = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitNewMed() }
                        .disabled(newMedName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    // MARK: - Bindings / persistence

    /// Writes the suppressed / no-cycle mode through the Repository (CYCL-03). A new timestamped
    /// `TreatmentState` is appended; `isSuppressed()` reads the latest.
    private var suppressedBinding: Binding<Bool> {
        Binding(
            get: { suppressed },
            set: { newValue in
                suppressed = newValue
                try? SwiftDataRepository(context: modelContext).setSuppressed(newValue)
            }
        )
    }

    private var bleedingTermBinding: Binding<TerminologyPreference.BleedingTerm> {
        Binding(
            get: { terminologyStore.preference.bleedingTerm },
            set: { terminologyStore.preference.bleedingTerm = $0 }
        )
    }

    /// Bounds free-text length (threat T-01-05) and writes back to the store. Empty strings are
    /// stored as `nil` so "unset" is distinguishable from "blank".
    private func commitFreeText(displayName: String, pronouns: String) {
        var pref = terminologyStore.preference
        let boundedName = String(displayName.prefix(TerminologyStore.maxDisplayNameLength))
        let boundedPronouns = String(pronouns.prefix(TerminologyStore.maxDisplayNameLength))
        pref.displayName = boundedName.isEmpty ? nil : boundedName
        pref.pronouns = boundedPronouns.isEmpty ? nil : boundedPronouns
        terminologyStore.preference = pref
    }

    // MARK: - Reminders bindings + handlers (CHCK-02)

    /// The master-toggle binding. Flipping ON runs the just-in-time enable flow (D-20); flipping OFF
    /// cancels every pending reminder.
    private var reminderEnabledBinding: Binding<Bool> {
        Binding(
            get: { reminders.enabled },
            set: { newValue in
                if newValue {
                    enableReminders()
                } else {
                    reminders.enabled = false
                    Task { await notificationScheduler.cancelAll() }
                }
            }
        )
    }

    /// The just-in-time enable flow (D-20, mirrors RESEARCH `enableReminders()`): request permission
    /// ONLY here (never at launch). If granted, seed a single evening default time when none exist and
    /// re-arm; if denied, surface the denied state. `requestAuthorization` lives exclusively in this
    /// handler so permission stays just-in-time.
    private func enableReminders() {
        Task {
            let granted = await notificationScheduler.requestAuthorization()
            authStatus = await notificationScheduler.authorizationStatus()
            if granted {
                reminders.enabled = true
                if reminders.times.isEmpty {
                    reminders.times = [ReminderSettings.defaultEveningReminder]
                }
                await notificationScheduler.reschedule(
                    times: reminders.timeComponents, quietHours: reminders.quietHours)
            } else {
                // Denied — keep the config OFF and let the denied-state UI guide the user to Settings.app.
                reminders.enabled = false
            }
        }
    }

    /// Re-arm the scheduler idempotently after any times / quiet-hours edit (D-19a). No-op when off.
    private func rearmReminders() {
        guard reminders.enabled else { return }
        Task {
            await notificationScheduler.reschedule(
                times: reminders.timeComponents, quietHours: reminders.quietHours)
        }
    }

    /// Append a new reminder time (defaults to the evening suggestion, with a fresh stable id) and re-arm.
    private func addReminderTime() {
        reminders.times.append(ReminderSettings.defaultEveningReminder)
        rearmReminders()
    }

    /// A binding editing the reminder time identified by `id` as a `Date`, resolving the row by its
    /// STABLE identity (WR-01 — never by index, which a concurrent delete could shift), persisting
    /// hour/minute back and re-arming on change.
    private func reminderTimeBinding(_ id: UUID) -> Binding<Date> {
        Binding(
            get: {
                guard let time = reminders.times.first(where: { $0.id == id }) else { return Date() }
                return Calendar.current.date(from: time.components) ?? Date()
            },
            set: { newDate in
                guard let index = reminders.times.firstIndex(where: { $0.id == id }) else { return }
                reminders.times[index].components = Calendar.current.dateComponents(
                    [.hour, .minute], from: newDate)
                rearmReminders()
            }
        )
    }

    /// Quiet-hours enable toggle (WR-02). ON installs the sensible default window (22:00–07:00);
    /// OFF clears `quietHours` back to `nil` so the user can turn quiet hours off again — neither path
    /// ever leaves a fabricated zero-width/inverted window.
    private var quietHoursEnabledBinding: Binding<Bool> {
        Binding(
            get: { reminders.quietHours != nil },
            set: { isOn in
                reminders.quietHours = isOn ? ReminderSettings.defaultQuietHours : nil
                rearmReminders()
            }
        )
    }

    /// Quiet-hours start binding. Only mutates the start bound of an EXISTING window (the toggle owns
    /// creation/clearing, WR-02) — no longer fabricates an end from the start.
    private var quietHoursStartBinding: Binding<Date> {
        Binding(
            get: { Self.date(from: reminders.quietHours?.start) },
            set: { newDate in
                guard let existing = reminders.quietHours else { return }
                let start = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                reminders.quietHours = QuietHours(start: start, end: existing.end)
                rearmReminders()
            }
        )
    }

    /// Quiet-hours end binding (symmetric with start).
    private var quietHoursEndBinding: Binding<Date> {
        Binding(
            get: { Self.date(from: reminders.quietHours?.end) },
            set: { newDate in
                guard let existing = reminders.quietHours else { return }
                let end = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                reminders.quietHours = QuietHours(start: existing.start, end: end)
                rearmReminders()
            }
        )
    }

    /// Render an hour/minute `DateComponents` as today's `Date` for a `DatePicker` (falls back to now).
    private static func date(from components: DateComponents?) -> Date {
        guard let components else { return Date() }
        return Calendar.current.date(from: components) ?? Date()
    }

    // MARK: - Manage-meds handlers (D-06)

    /// Load the active (non-archived) saved meds from the Repository.
    private func reloadMeds() {
        savedMeds = (try? SwiftDataRepository(context: modelContext).savedMedications()) ?? []
    }

    /// Commit a new med. Free-text is bounded at the Repository seam (`maxNoteLength` prefix-clamp,
    /// threat T-03-10) — clamp here too so a pathological paste never reaches persistence unbounded.
    private func commitNewMed() {
        let name = String(newMedName.prefix(SwiftDataRepository.maxNoteLength))
        let note = String(newMedNote.prefix(SwiftDataRepository.maxNoteLength))
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }
        let trimmedNote = note.trimmingCharacters(in: .whitespaces)
        try? SwiftDataRepository(context: modelContext).addMedication(
            name: trimmedName, note: trimmedNote.isEmpty ? nil : trimmedNote)
        showingAddMed = false
        reloadMeds()
    }

    /// Soft-archive a saved med (D-06) — never a hard delete. Prior "taken" history keyed by its id
    /// stays valid.
    private func removeMed(_ med: SchemaV1.Medication) {
        try? SwiftDataRepository(context: modelContext).archiveMedication(med.id)
        medPendingRemoval = nil
        reloadMeds()
    }

    // MARK: - Refresh from Health (DATA-05, D-10)

    /// "Refresh from Health" (D-10): pull new/changed samples across every domain, then the service fires
    /// the Phase-8 recompute (D-12) so insights reflect any imported data. A denied/empty domain
    /// contributes nothing (SC3) — the action is always safe to tap and never nags. No read-status probe.
    private func refreshFromHealth() {
        let service = healthImportService
        Task {
            for domain in HealthDomain.allCases {
                await service.importNew(for: domain)
            }
        }
    }
}

/// The bytes of a picked backup file, identified so a sheet can be presented for it.
private struct PickedBackup: Identifiable {
    let id = UUID()
    let data: Data
}
