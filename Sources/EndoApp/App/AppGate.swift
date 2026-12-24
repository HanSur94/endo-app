// Requirement: ONBD-01 — the consent gate (RESEARCH §Code Examples, Pattern 3).
//
// `AppGate` is the top-level route for the whole app. It reads the injected consent state and
// shows EITHER the consent prompt (when not consented) OR the main shell (when consented). The
// critical security invariant (threat T-01-03 / T-02-06): `HomeView` — the ONLY path that constructs
// the health-data logging UI — is built exclusively in the `.consented` branch. No health-data
// processing is reachable before opt-in.
//
// The `.notConsented` branch renders the warm `OnboardingView` (disclaimer ONBD-02 + privacy link
// ONBD-04 before the explicit consent action ONBD-01). The `.consented` branch renders the main
// shell (`HomeView` — day history + "Log today" editor, routing to `SettingsView` for withdraw +
// customization). `HomeView` replaced the Phase-1 `WalkingSkeletonView` in Plan 02-02.
//
// DEEP-LINK CONSENT INVARIANT (D-16 / T-03-14): the reminder notification deep-link flips a
// `CheckInRouter` flag, but the check-in sheet is presented by `HomeView` — which AppGate builds ONLY
// in the `.consented` branch below. The router carries a non-sensitive intent flag, not health data,
// and presentation is therefore gated by this switch: a deep-link can never surface the check-in sheet
// before opt-in. In the `.notConsented` branch the router flag is simply not observed (no health UI).
import SwiftUI
import SwiftData
import CoreData

struct AppGate: View {
    @Environment(\.consentStore) private var consent

    var body: some View {
        // Reading `consent.state` is the routing decision (ONBD-01). The `@Observable` store
        // re-renders this view when consent is granted/withdrawn.
        switch consent.state {
        case .notConsented:
            // Warm onboarding: disclaimer (ONBD-02) + privacy link (ONBD-04) before consent (ONBD-01).
            // The deep-link CheckInRouter flag is deliberately NOT observed here — no health UI, no
            // check-in sheet can be presented before consent (T-03-14).
            OnboardingView()
        case .consented:
            // The ONLY branch that constructs the health-data logging UI (T-01-03 / T-02-06 / T-08-12).
            // A bottom `TabView` exposes Home + the Insights dashboard — BOTH built solely here, so no
            // health UI (including the Insights dashboard reading health-derived insights) is constructed
            // before explicit consent. `HomeView` still observes `\.checkInRouter` for the reminder
            // deep-link, so deep-link presentation stays consent-gated by construction (D-16).
            ConsentedShell()
        }
    }
}

/// The three consented-shell tabs, used as the `TabView(selection:)` tag values (SCAT-04). A typed enum
/// (NOT an `Int`) so the `.correlation` card affordance can programmatically select `.explore` to drive the
/// scatter deep-link, and the selection stays an obvious symbol at every call site. NEVER persisted — the
/// selected tab is ephemeral UI state.
enum ConsentedTab {
    case log, insights, explore
}

/// The consented-only main shell (T-08-12): a bottom `TabView` with the "Log" (Home) tab, the
/// "Insights" dashboard tab (`tab.insights`, UI-SPEC §D), and the "Explore" overlay-lanes tab
/// (`tab.explore`, UI-SPEC §A — Phase 15). Constructed EXCLUSIVELY in AppGate's `.consented` branch —
/// the dashboard AND Explore, like the logging UI, are never built before opt-in (T-15-10:
/// consent-by-construction — the Explore tab is unreachable before opt-in because the `TabView` itself
/// exists only in this branch).
///
/// SCAT-04: the bare `TabView` becomes `TabView(selection:)` over a `ConsentedTab` `@State`, with a per-tab
/// `.tag`, so the `.correlation` card's "See the days behind this" affordance can switch to the Explore tab.
/// The `selectedTab` binding is threaded into `InsightsView` so the affordance closure selects `.explore`
/// after setting the router payload. The selected tab is ephemeral view `@State` — never persisted.
private struct ConsentedShell: View {
    /// The active tab. Ephemeral view `@State`, defaulting to `.log` (the shipped landing tab). Drives the
    /// `TabView(selection:)` so the scatter deep-link affordance can programmatically switch to `.explore`.
    @State private var selectedTab: ConsentedTab = .log

    /// What this launch is saving to. Anything but `.persistent` shows a banner above every tab (#33).
    @Environment(\.storeHealth) private var storeHealth
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.healthImportService) private var healthImportService
    @Environment(\.notificationScheduler) private var notificationScheduler
    @Environment(\.checkInRouter) private var checkInRouter
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// iPad at regular width: a sidebar beside the content replaces the tab bar (issue #49). The
    /// `TabView` stays the same view either way, so every tab keeps its state when the window is
    /// resized into or out of Split View.
    private var usesSidebar: Bool {
        BloomLayout.usesSidebar(
            isPad: UIDevice.current.userInterfaceIdiom == .pad, horizontalSizeClass: horizontalSizeClass)
    }

    // Apply the Bloom palette to the stock tab bar ONCE (petal-tinted appearance + plum selection) so
    // the chrome matches the reskin while the native tab items — and the `tab.insights` id on the
    // Insights tab-item label — stay exactly as the XCUITest queries expect (quick task 260615-wld).
    init() {
        let appearance = BloomTabBarAppearance.make()
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        // The banner sits ABOVE the tabs in a stack (not as a safe-area inset), so every tab's own
        // header and toolbar are pushed down instead of being covered. It renders nothing normally.
        VStack(spacing: 0) {
            StoreHealthBanner(health: storeHealth)
                .padding(.bottom, storeHealth == .persistent ? 0 : 8)
            HStack(spacing: 0) {
                if usesSidebar {
                    BloomSidebar(selection: $selectedTab)
                    Divider().ignoresSafeArea()
                }
                tabs
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        // The check-in is presented from the Log tab: a reminder, a shortcut or the "Log now" action
        // that arrives while another tab is open brings that tab forward (issue #46).
        .onChange(of: checkInRouter.presentCheckIn) { _, wanted in
            if wanted { selectedTab = .log }
        }
        // Issue #32: the same day logged on two devices arrives as two rows after sync. Fold them at
        // launch, on returning to the app, and shortly after the store reports a change from iCloud.
        .task {
            tidyStore()
            refillReminders()
            refreshHealth()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                tidyStore()
                refillReminders()
                refreshHealth()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
                .debounce(for: .seconds(3), scheduler: RunLoop.main)
        ) { _ in tidyStore() }
    }

    /// Reminders are single requests for the coming days (issue #37); each visit to the app fills the
    /// days up again. Nothing happens while reminders are off.
    private func refillReminders() {
        let settings = ReminderSettings()
        guard settings.enabled else { return }
        let scheduler = notificationScheduler
        let times = settings.timeComponents
        let quiet = settings.quietHours
        Task { await scheduler.reschedule(times: times, quietHours: quiet) }
    }

    /// Day keys for rows from 1.1.0 (#36), duplicate rows from a sync (#32), derived rows 1.1.0 left
    /// in the synced store (#41). Best-effort: a failure leaves the rows as they are and is retried at
    /// the next trigger.
    private func tidyStore() {
        SwiftDataRepository(context: modelContext).runMaintenance()
    }

    /// Import what is new in Apple Health when the app comes to the front (issue #40), at most every
    /// 15 minutes, and only after the user has been through the Health connect step. Reading asks for
    /// nothing: the permission sheet only ever appears from that step.
    private func refreshHealth() {
        guard UserDefaults.standard.bool(forKey: "health.connect.decided") else { return }
        let service = healthImportService
        Task { await service.refreshAll(automatic: true) }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .toolbar(usesSidebar ? .hidden : .automatic, for: .tabBar)
                .tabItem {
                    Label("Log", systemImage: "square.and.pencil")
                }
                .tag(ConsentedTab.log)

            // The Insights dashboard observes the scatter router (via the env) and, on the affordance tap,
            // selects the Explore tab through this binding (SCAT-04).
            InsightsView(selectedTab: $selectedTab)
                .toolbar(usesSidebar ? .hidden : .automatic, for: .tabBar)
                .tabItem {
                    // The id MUST live on the tab-item label: a `.accessibilityIdentifier` on the tab's
                    // CONTENT view does not propagate to the tab-bar button XCUITest queries (UI-SPEC §D).
                    Label("Insights", systemImage: "chart.line.uptrend.xyaxis")
                        .accessibilityIdentifier("tab.insights")
                }
                .tag(ConsentedTab.insights)

            ExploreView()
                .toolbar(usesSidebar ? .hidden : .automatic, for: .tabBar)
                .tabItem {
                    // Mirror the id-on-Label pattern (Pitfall 5): the id MUST be on the `Label`, not the
                    // content view, to reach the tab-bar button. Symbol `square.stack.3d.up` (lanes-
                    // evocative — DISTINCT from Insights' `chart.line.uptrend.xyaxis`, UI-SPEC §A).
                    Label("Explore", systemImage: "square.stack.3d.up")
                        .accessibilityIdentifier("tab.explore")
                }
                .tag(ConsentedTab.explore)
        }
        .tint(Color.plum)
    }
}

/// The sidebar of the iPad layout (issue #49): the same three destinations as the tab bar.
private struct BloomSidebar: View {
    @Binding var selection: ConsentedTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "OpenEndo")
                    .bloomTitle()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 14)
                    .accessibilityAddTraits(.isHeader)
                // The same ids as the tab-bar items they stand in for, so one UI test drives both.
                row(.log, "Log", "square.and.pencil", id: "tab.log")
                row(.insights, "Insights", "chart.line.uptrend.xyaxis", id: "tab.insights")
                row(.explore, "Explore", "square.stack.3d.up", id: "tab.explore")
            }
            .padding(.horizontal, 12)
            .padding(.top, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .clearsWindowControls()
        .frame(width: BloomLayout.sidebarWidth)
        .background(Color.petal.opacity(0.35).ignoresSafeArea())
        .accessibilityIdentifier("sidebar")
    }

    private func row(_ tab: ConsentedTab, _ title: LocalizedStringKey, _ symbol: String, id: String) -> some View {
        let isSelected = selection == tab
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            selection = tab
        } label: {
            Label(title, systemImage: symbol)
                .font(.body.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.plum : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(isSelected ? Color.petal : Color.clear, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        // Not by colour alone (Differentiate Without Colour, issue #43).
        .selectionOutline(isSelected, in: shape)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(id)
        .hoverEffect(.highlight)
    }
}
