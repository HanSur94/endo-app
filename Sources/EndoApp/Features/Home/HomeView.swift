// Requirement: D-13 — the real home screen, replacing `WalkingSkeletonView`.
//
// Reachable ONLY from `AppGate`'s `.consented` branch (T-01-03 / T-02-06 carried): by construction
// no logging UI is built before consent. It shows:
//   - a reverse-chronological day history list (`@Query(sort: \DayEntry.date, order: .reverse)`),
//     rows id `home.dayRow.<index>`, each a brief symptom/bleeding summary line;
//   - ONE primary action for logging today (`home.dailyCheckInButton`, the fast check-in) with the
//     detailed editor as a secondary link under it (`home.logTodayButton`) — issue #44;
//   - the gear -> `SettingsView` toolbar route (`home.settingsButton`, carried from the skeleton);
//   - the cycle-summary slot (`home.cycleSummary`).
//
// VISUAL (quick task 260615-wld): restyled to the Bloom design system — a warm canvas, a rose→plum
// gradient cycle card with a decorative progress ring, a plum primary check-in CTA, a tinted quick-log
// tile row, an honest "Not medical advice"-tagged insight teaser, and light surface history rows. This
// is a RESTYLE: every @Query/@State/@Environment, the editingDay/presentingCheckIn sheets, the deep-link
// router wiring, delete/summaryLine/hasAppleHealthSource, and EVERY accessibility identifier are unchanged.
//
// QUICK 261212-dar: the header carries the chosen companion avatar (→ picker), and two cards join the
// stack — "Your week" (the last seven days with a checkmark on each logged one, the current run, a link
// to the progress screen) and the optional daily affirmation. All of it is derived from the SAME
// `days` @Query below via the pure `LoggingProgress`; nothing new is stored except two display
// preferences in `UserDefaults`.
//
// MV pattern (D-12): the view reads `@Query` and presents the editor; no ViewModel.
// Copy posture (D-14): the bleeding noun resolves through `Terminology`; no hard-coded gendered copy.
import SwiftUI
import SwiftData
import StoreKit

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.terminologyStore) private var terminologyStore

    // Reverse-chronological day history (D-13). DayEntry is the per-day anchor the editor writes.
    @Query(sort: \CurrentSchema.DayEntry.date, order: .reverse) private var days: [CurrentSchema.DayEntry]

    @State private var editingDay: Date?
    /// The history shows this many days; "Show earlier days" adds a page (issue #39).
    @State private var visibleDayCount = SwiftDataRepository.historyPageSize
    /// One summary per visible day, built with four range reads whenever the data may have changed —
    /// not several reads per row on every render (issue #39). `nil` after a failed read.
    @State private var summaries: [Date: HomeDaySummary]? = [:]
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Presents the fast `DailyCheckInView` sheet (CHCK-01). Driven by the prominent Home CTA AND, via
    /// the injected `@Observable CheckInRouter`, by the reminder notification deep-link (D-16).
    @State private var presentingCheckIn = false
    /// The history day waiting for the "delete this day?" confirmation (issue #44).
    @State private var dayPendingDeletion: Date?
    /// The clock the greeting is read from. Injected so a test or a preview can fix the time of day;
    /// re-read whenever the app comes back to the front.
    var clock: () -> Date = { .now }
    @State private var now: Date?

    /// The deep-link router (D-16). The notification delegate flips `router.presentCheckIn`; this view
    /// mirrors it into local `.sheet` state so the check-in sheet is presented INSIDE the consented
    /// branch only (AppGate builds HomeView solely in `.consented`).
    @Environment(\.checkInRouter) private var router
    /// The system's "rate this app" prompt (issue #47). `ReviewPromptPolicy` decides when.
    @Environment(\.requestReview) private var requestReview

    // Display preferences (quick 261212-dar) — device-local, not health data.
    @AppStorage(AvatarPreference.selectedKey) private var selectedAvatarRaw = Avatar.starter.rawValue
    @AppStorage(AvatarPreference.seenUnlockedCountKey) private var seenUnlockedCount = 1
    @AppStorage(AffirmationCopy.enabledKey) private var affirmationsEnabled = true

    /// Logged days + streaks, derived from the `DayEntry` anchors (see `LoggingProgress`).
    private var progress: LoggingProgress { LoggingProgress(dates: days.map(\.localDay)) }

    private var terminology: Terminology {
        Terminology(preference: terminologyStore.preference)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    // Cycle summary (CYCL-02/03/04): the rose→plum gradient card with a decorative ring.
                    cycleCard

                    // The ONE primary logging action (fast check-in) + the detailed editor as a link (#44).
                    checkInCard

                    // Which days are logged + the current run (quick 261212-dar).
                    weekCard

                    // The optional daily affirmation (quick 261212-dar; Settings switch).
                    if affirmationsEnabled { AffirmationCard() }

                    // Honest insight teaser carrying the "Not medical advice" tag.
                    insightTeaser

                    historySection
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
                // iPad: one readable column instead of cards stretched across the screen (#49).
                .readableContentWidth()
            }
            .background(Color.canvas)
            .scrollContentBackground(.hidden)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(Color.plum)
                    }
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("home.settingsButton")
                }
            }
            .sheet(item: $editingDay) { day in
                NavigationStack {
                    DayLogEditorView(day: day)
                }
            }
            // The fast daily check-in sheet (CHCK-01). Presented by the Home CTA or the deep-link.
            .sheet(isPresented: $presentingCheckIn) {
                NavigationStack {
                    DailyCheckInView()
                }
            }
            // Deep-link (D-16): when the notification delegate flips the router flag, present the sheet
            // (and clear the flag so a later tap re-triggers). Mirrored INSIDE the consented branch only.
            .onChange(of: router.presentCheckIn) { _, shouldPresent in
                if shouldPresent {
                    presentingCheckIn = true
                    router.presentCheckIn = false
                }
            }
            .confirmationDialog(
                "Delete this day's log?",
                isPresented: Binding(
                    get: { dayPendingDeletion != nil },
                    set: { if !$0 { dayPendingDeletion = nil } }),
                titleVisibility: .visible,
                presenting: dayPendingDeletion
            ) { day in
                Button("Delete", role: .destructive) { delete(day) }
                    .accessibilityIdentifier("home.dayRow.deleteConfirm")
                Button("Cancel", role: .cancel) {}
            } message: { day in
                // The date, then the same sentence the editor's own delete confirmation shows.
                Text(day, format: .dateTime.weekday(.wide).month(.wide).day())
                    + Text(verbatim: "\n")
                    + Text("This removes the symptoms, pain areas, bleeding, and note logged for this day. It cannot be undone.")
            }
            .onChange(of: router.lastCheckInSaved) { _, saved in
                if saved != nil { askForRatingIfDue() }
            }
            .onAppear {
                now = clock()
                // Honor a deep-link that arrived before HomeView was on screen (tap-to-launch).
                if router.presentCheckIn {
                    presentingCheckIn = true
                    router.presentCheckIn = false
                }
            }
        }
    }

    // MARK: - Sections (visual)

    /// A greeting for the time of day (issue #44, `Greeting`) + a serif date heading.
    private var header: some View {
        let progress = progress
        let avatar = Avatar.resolved(storedRaw: selectedAvatarRaw, progress: progress)
        // A companion unlocked since the picker was last opened shows a small "new" dot on the badge.
        let hasNewCompanion = Avatar.unlocked(with: progress).count > seenUnlockedCount

        // At the accessibility text sizes the date goes under the companion: beside it, the longest
        // weekdays ("Donnerstag") do not fit on a line and are broken inside the word (issue #43).
        let layout = BloomLayout.stacksChoicesVertically(dynamicTypeSize)
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            NavigationLink {
                AvatarPickerView()
            } label: {
                AvatarBadge(avatar: avatar, size: 52)
                    .overlay(alignment: .topTrailing) {
                        if hasNewCompanion {
                            Circle()
                                .fill(Color.rose)
                                .frame(width: 12, height: 12)
                                .overlay(Circle().stroke(Color.canvas, lineWidth: 2))
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(ProgressCopy.avatarTitle): \(avatar.name)"))
            .accessibilityValue(Text(hasNewCompanion ? ProgressCopy.newAvatar : ""))
            .accessibilityHint(Text(ProgressCopy.chooseAvatar))
            .accessibilityIdentifier("home.avatarButton")

            VStack(alignment: .leading, spacing: 4) {
                EyebrowLabel(text: Greeting.at(now ?? clock()).text)
                    .accessibilityIdentifier("home.greeting")
                Text(now ?? clock(), format: .dateTime.weekday(.wide).month(.wide).day())
                    .bloomTitle()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = clock() } }
    }

    /// "Your week" (quick 261212-dar): the last seven days, a checkmark on each logged one, the current
    /// run as a chip, and the way into the progress screen. Tapping a day opens it in the day editor —
    /// the same sheet the history rows use. No chip at a run of 0: there is no "lost" state to show.
    private var weekCard: some View {
        let progress = progress
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                EyebrowLabel(text: ProgressCopy.weekTitle)
                Spacer()
                if progress.currentStreak > 0 {
                    BloomChip(text: ProgressCopy.streakLine(progress.currentStreak), systemImage: "flame")
                        .accessibilityIdentifier("home.week.streak")
                }
            }
            WeekStripView(progress: progress) { day in
                editingDay = day
            }
            HStack {
                Text(progress.loggedToday ? ProgressCopy.todayDone : ProgressCopy.todayOpen)
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                Spacer()
                NavigationLink {
                    LoggingProgressView()
                } label: {
                    HStack(spacing: 4) {
                        Text(ProgressCopy.openProgress)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.plum)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.week.openProgress")
            }
        }
        .bloomCard()
        .accessibilityIdentifier("home.weekCard")
    }

    /// The rose→plum gradient cycle card wrapping `CycleSummaryView`, with a decorative progress ring
    /// and an "Estimate from your cycles" chip. The ring is purely decorative — no fabricated value.
    private var cycleCard: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 14) {
                EyebrowLabel(text: String(localized: "Your cycle"), tint: .white.opacity(0.85))
                CycleSummaryView()
                    .environment(\.colorScheme, .dark)   // light text on the gradient (children stay)
                BloomChip(
                    text: String(localized: "Estimate from your cycles"),
                    systemImage: "calendar",
                    background: .white.opacity(0.18),
                    foreground: .white,
                    border: .white.opacity(0.3)
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)

            // Decorative ring — neutral when no value is available, never a fabricated reading.
            Circle()
                .trim(from: 0, to: 0.62)
                .stroke(Color.white.opacity(0.65), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .frame(width: 44, height: 44)
                .rotationEffect(.degrees(-90))
                .padding(20)
                .accessibilityHidden(true)
        }
        .background(
            LinearGradient(
                colors: [Color.heroStart, Color.heroEnd],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .shadow(color: Color.plumFill.opacity(0.22), radius: 18, x: 0, y: 10)
    }

    /// The logging card (issue #44): ONE primary action — the fast check-in for today
    /// (`home.dailyCheckInButton`) — and, under it, the detailed editor as a plain link
    /// (`home.logTodayButton`, same id and same action as before: `editingDay = startOfDay`).
    private var checkInCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Take a moment for today").bloomH3()
            Text("A quick check-in keeps your patterns rich and personal.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .wrapsFully()
            Button {
                presentingCheckIn = true
            } label: {
                Label(String(localized: "Log today"), systemImage: "checkmark.circle")
            }
            .bloomPrimaryButton()
            .accessibilityIdentifier("home.dailyCheckInButton")

            Button {
                editingDay = Calendar.current.startOfDay(for: .now)
            } label: {
                HStack(spacing: 4) {
                    Text("Open the detailed editor")
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.plum)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.logTodayButton")
        }
        .bloomCard()
    }

    /// An honest insight teaser — presentational chrome carrying the allowed-framing "Not medical advice"
    /// tag, pointing toward the Insights tab. No fabricated insight content.
    private var insightTeaser: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                EyebrowLabel(text: String(localized: "Insights"))
                Spacer()
                BloomChip(text: String(localized: "Not medical advice"), systemImage: "info.circle")
            }
            Text("Your patterns build over time")
                .bloomH3()
            Text("As you log, the Insights tab surfaces trends and possible associations in your own data.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .wrapsFully()
        }
        .bloomCard()
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            EyebrowLabel(text: String(localized: "History"))
            if days.isEmpty {
                Text("No days logged yet. Tap \u{201C}Log today\u{201D} to start.")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .bloomCard()
            } else {
                VStack(alignment: .leading, spacing: 12) {   // not lazy: a page is 30 rows, and rows below the fold must exist for VoiceOver and the UI tests
                    ForEach(Array(days.prefix(visibleDayCount).enumerated()), id: \.element.id) { index, day in
                        Button {
                            editingDay = day.localDay
                        } label: {
                            dayRow(day)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.dayRow.\(index)")
                        // Delete from the row (issue #44). The rows are cards in a stack, not `List`
                        // rows, so a swipe action never appeared here; a context menu does (touch and
                        // hold; VoiceOver lists it under Actions). It asks first, like the editor.
                        .contextMenu {
                            Button {
                                editingDay = day.localDay
                            } label: {
                                Label("Edit", systemImage: "square.and.pencil")
                            }
                            .accessibilityIdentifier("home.dayRow.\(index).edit")
                            Button(role: .destructive) {
                                dayPendingDeletion = day.localDay
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .accessibilityIdentifier("home.dayRow.\(index).delete")
                        }
                    }
                }
                if days.count > visibleDayCount {
                    Button {
                        visibleDayCount += SwiftDataRepository.historyPageSize
                    } label: {
                        Text("Show earlier days")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.plum)
                    .accessibilityIdentifier("home.history.showEarlier")
                }
            }
        }
        .onAppear(perform: rebuildSummaries)
        .onChange(of: days.count) { _, _ in rebuildSummaries() }
        .onChange(of: visibleDayCount) { _, _ in rebuildSummaries() }
        // An edit can change a day's symptoms without touching its `DayEntry`, so the sheets closing
        // and the app coming back to the foreground rebuild too.
        .onChange(of: editingDay) { _, day in if day == nil { rebuildSummaries() } }
        .onChange(of: presentingCheckIn) { _, presenting in if !presenting { rebuildSummaries() } }
        .onChange(of: scenePhase) { _, phase in if phase == .active { rebuildSummaries() } }
        // Entries arriving from iCloud change the store without any of the triggers above. The delay
        // lets a burst of changes settle (and the duplicate fold in `AppGate`, which waits 3 s, run first).
        .onReceive(
            NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
                .debounce(for: .seconds(4), scheduler: RunLoop.main)
        ) { _ in rebuildSummaries() }
    }

    /// Read the visible days' summaries in one go (issue #39).
    private func rebuildSummaries() {
        let visible = days.prefix(visibleDayCount)
        let visibleDays = visible.map(\.localDay)
        guard let newest = visibleDays.max(), let oldest = visibleDays.min() else {
            summaries = [:]
            return
        }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: min(oldest, newest))
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: max(oldest, newest))) ?? newest
        summaries = try? SwiftDataRepository(context: modelContext).historySummaries(from: start, to: end)
    }

    // MARK: - Actions

    /// After a saved check-in: ask for an App Store rating if this is a good moment and this version
    /// has not asked yet (issue #47, `ReviewPromptPolicy`). Never in a UI-test run.
    private func askForRatingIfDue() {
        guard !LaunchOptions.current().uiTestReset else { return }
        let today = Calendar.current.startOfDay(for: .now)
        let form = try? SwiftDataRepository(context: modelContext).dayForm(on: today)
        let severities = (form?.severities.values.map { $0 } ?? []) + (form?.painSeverities.values.map { $0 } ?? [])
        let moment = ReviewPromptPolicy.Moment(
            justCheckedIn: true, currentStreak: progress.currentStreak, worstSeverityToday: severities.max())
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard ReviewPromptPolicy.askIfDue(moment, appVersion: version) else { return }
        Task {
            // Let the check-in sheet finish closing first.
            try? await Task.sleep(for: .seconds(1.5))
            requestReview()
        }
    }

    /// Delete a whole day's log (SYMP-04 / D-06). The `@Query` re-renders the list AND any derived
    /// cycle summary immediately — no manual refresh.
    private func delete(_ date: Date) {
        try? SwiftDataRepository(context: modelContext).deleteDay(date)
        rebuildSummaries()
    }

    // MARK: - Row

    private func dayRow(_ day: CurrentSchema.DayEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(day.localDay, style: .date)
                .font(.headline)
                .foregroundStyle(Color.ink)
            Text(summaryLine(for: day.localDay))
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
            // Provenance (D-03): when ANY field for this day was filled from an imported sample, show the
            // "from Apple Health" badge so the user knows the value came from Apple Health, not their own
            // logging. Manual-wins means a day with only manual data shows NO badge; a denied/empty import
            // contributes no `.appleHealth` source, so no badge is fabricated (SC3 honesty for provenance).
            if summary(for: day.localDay)?.fromAppleHealth == true {
                HealthSourceBadge()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.strokeSubtle, lineWidth: 1)
        )
    }

    /// The summary built for `date` by `rebuildSummaries`, or `nil` when the read failed.
    private func summary(for date: Date) -> HomeDaySummary? {
        guard let summaries else { return nil }
        return summaries[Calendar.current.startOfDay(for: date)] ?? HomeDaySummary()
    }

    /// A brief, neutral summary of the day's logged data (copy via `Terminology`).
    ///
    /// WR-07: a fetch error is SURFACED, not swallowed to `[]` — silently mapping a store error to an
    /// empty result would misreport a day that actually has logged symptoms/bleeding as "Note only",
    /// misrepresenting the user's own health data. On failure we say so explicitly instead.
    private func summaryLine(for date: Date) -> String {
        guard let summary = summary(for: date) else {
            return String(localized: "Couldn't load this day")
        }
        let symptomCount = summary.symptomCount
        let bleeding = summary.flow
        let feelingCount = summary.feelingCount

        var parts: [String] = []
        if symptomCount > 0 {
            // Whole phrases per case (not a glued plural suffix) so each one can be translated.
            parts.append(symptomCount == 1
                ? String(localized: "1 symptom")
                : String(localized: "\(symptomCount) symptoms"))
        }
        if let bleeding {
            // English lowercases the flow label mid-line; German keeps its capital (AppLanguage).
            let flowLabel = AppLanguage.midSentence(bleeding.plainLabel)
            parts.append("\(terminology.bleedingNoun): \(flowLabel)")
        }
        // Feelings logged that day (quick 261212-dar): a count only, like the symptoms.
        if feelingCount > 0 {
            parts.append(feelingCount == 1
                ? String(localized: "1 feeling")
                : String(localized: "\(feelingCount) feelings"))
        }
        return parts.isEmpty ? String(localized: "Note only") : parts.joined(separator: " \u{00B7} ")
    }
}

// Allow a `Date` to drive `.sheet(item:)`.
extension Date: @retroactive Identifiable {
    public var id: TimeInterval { timeIntervalSince1970 }
}
