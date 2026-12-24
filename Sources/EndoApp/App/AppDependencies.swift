// Requirement: D-22 — composition root wiring the ModelContainer + services into the Environment.
//
// `AppDependencies` is the single place that constructs the SwiftData `ModelContainer` (via
// `makeModelContainer()`, behind the SyncMode flag) and the `ConsentStore`, and exposes them for
// injection into the SwiftUI Environment. Later phases add more services here (sync, insights,
// HealthKit import) without touching the views.
//
// The consent store is exposed through a custom `EnvironmentKey` (`\.consentStore`) so `AppGate`
// can read it; the model container is injected via SwiftUI's built-in `.modelContainer(_:)`.
import SwiftUI
import SwiftData
import EndoInsights   // ExploreSeriesCatalog (the -uitest-scatter-axes seam resolves series ids)

/// The app's composition root (D-22). Built once at launch by `EndoAppApp`.
@MainActor
final class AppDependencies {
    /// The SwiftData container (local-only `.none` in Phase 1, behind the SyncMode flag).
    let modelContainer: ModelContainer
    /// What this launch is persisting to (issue #33). Anything but `.persistent` is shown to the user.
    let storeHealth: StoreHealth
    /// The consent gate's persistence seam (ONBD-01). Concrete UserDefaults-backed impl.
    let consentStore: UserDefaultsConsentStore
    /// The terminology/identity preference store (ONBD-03, D-07). UserDefaults-backed, outside the
    /// synced store.
    let terminologyStore: TerminologyStore
    /// The local-notification scheduling seam (CHCK-02, D-17). Concrete `UNUserNotificationCenter`
    /// wrapper; the Settings reminders section drives it, and `EndoAppApp` injects it at the App root
    /// (Plan 04) alongside the deep-link delegate.
    let notificationScheduler: any NotificationScheduler
    /// The notification deep-link router (D-16). The `UNUserNotificationCenterDelegate` flips its flag
    /// on a reminder tap; the consented-branch UI presents `DailyCheckInView`. Injected at the App root.
    let checkInRouter: CheckInRouter
    /// The cross-tab scatter deep-link router (SCAT-04). The `.correlation` card affordance sets its
    /// non-sensitive `PendingScatter` payload; the consented-branch `ExploreView` consumes it to prefill the
    /// scatter + switch mode. Carries only catalog series ids (public) — no health data; ephemeral, never
    /// persisted. Injected at the App root alongside `checkInRouter`.
    let exploreScatterRouter: ExploreScatterRouter
    /// The insights integration coordinator (D-01/D-04/D-13). Reads snapshots+dismissed on the main actor,
    /// runs the pure `InsightsEngine` off-main, caches by fingerprint, and publishes `[Insight]` for the
    /// dashboard (08-03/08-04). Constructed AFTER the container resolves so it can capture a live
    /// `SwiftDataRepository`. Injected via `\.insightsCoordinator`.
    let insightsCoordinator: InsightsCoordinator
    /// The account-availability seam (DATA-02/03, D-03). Resolved once at launch to decide local-vs-cloud
    /// sync BEFORE the container is built (P-2); also injected into the Environment so SettingsView (04-02)
    /// can show the iCloud sync status. `Sendable` (NOT `@MainActor`) — read off-main at build time.
    let accountAvailability: any AccountAvailability
    /// The HealthKit import orchestrator (DATA-05, D-09/D-12). Composes the selected `HealthDataReading`
    /// (the real `SystemHealthDataReading` on a normal launch, or `FixtureHealthDataReading` under a
    /// `-uitest-health-*` arg) + the per-domain `HealthAnchorStore` + a persist closure wrapping the
    /// Repository imported CRUD + a recompute closure firing the Phase-8 `InsightsCoordinator.dataChanged()`
    /// (D-12). Consent UI is gated behind AppGate; the service is consent-guarded too (T-09-08). Injected
    /// via `\.healthImportService` so the connect/rationale/refresh UI (09-03) can drive it.
    let healthImportService: HealthImportService
    /// Test-only deterministic chart-scrub selection day (`LaunchOptions.scrubDay`). `nil` on every
    /// normal launch and in every Release build — injected via `\.uiTestScrubDay` so `InsightTrendChart`
    /// can set a deterministic selection without any gesture coordinates.
    let uiTestScrubDay: Date?
    /// How the store was opened: mirrored to iCloud, or local-only (no account, or no consent — #34).
    let syncMode: SyncMode
    /// The optional app lock (issue #42) and the window that covers the content for it and in the app
    /// switcher. Both carry over when the store is reopened, so a reopen never opens a locked app.
    let appLock: AppLock
    let privacyShield: PrivacyShield
    /// The dependencies of this process, for code that the system calls outside the view tree (the App
    /// Intents of issue #46). Set by the newest instance.
    private(set) static weak var current: AppDependencies?
    /// Keeps the Home Screen widget's small file in step with the log (issue #46).
    let widgetPublisher: WidgetPublisher
    /// What the launch arguments asked for (always the defaults in a Release build).
    let options: LaunchOptions

    /// - Parameter options: what the launch arguments ask for. Release builds always get the defaults
    ///   (`LaunchOptions.current()` ignores the arguments there), so the UI-test seams are Debug-only.
    /// - Parameter previous: the dependencies being replaced when consent changes whether the store
    ///   is synced (issue #34). The consent store, the routers, the scheduler and the local store are
    ///   taken over, so the screens and the notification delegate keep talking to the same objects.
    init(options: LaunchOptions = .current(), replacing previous: AppDependencies? = nil) {
        self.options = options
        let uiTestReset = options.uiTestReset
        if uiTestReset {
            // Every UI run starts at the consent gate…
            UserDefaults.standard.removeObject(forKey: "consent.grantedAt")
            // …with the FRESH passive Health connect affordance (`health.connect.button`)…
            UserDefaults.standard.removeObject(forKey: "health.connect.decided")
            // …and as a first visit to Insights: full not-medical-advice text, no "new" marks (issue #45).
            UserDefaults.standard.removeObject(forKey: "insights.disclaimerSeen")
            UserDefaults.standard.removeObject(forKey: "insights.seenSignalKeys")
        }
        self.uiTestScrubDay = options.scrubDay
        // A report PDF left in the temporary directory by an app that was closed while the preview was
        // open (issue #42). Only at a real launch: a store reopen must not pull the file from under an
        // open preview.
        if previous == nil { ReportTempFiles.removeAll() }

        #if DEBUG
        // Developer-only: `-initialize-cloudkit-schema` creates the CloudKit Development schema
        // (throwaway store; never touches the real one). No-op without the launch argument.
        CloudKitSchemaInitializer.runIfRequested()
        #endif

        // Resolve account availability FIRST, then derive `SyncMode` BEFORE building the container
        // (RESEARCH Pattern 2 / Pitfall P-2 — the local-only path must be a genuine `.none` store).
        // `uiTestReset` forces deterministic local-only so UI tests never touch a real iCloud account.
        // The resolved `SyncMode`/account state lives ONLY here in code, NEVER in the synced store
        // (D-15 / threat T-04-04).
        let availability: any AccountAvailability =
            uiTestReset ? StubAccountAvailability(isICloudAvailable: false) : SystemAccountAvailability()
        self.accountAvailability = availability
        // Consent decides too (issue #34): without it the store is local-only, so nothing is uploaded
        // or downloaded before consent is given or after it is withdrawn.
        let consentStore = previous?.consentStore ?? UserDefaultsConsentStore()
        self.consentStore = consentStore
        let syncMode = SyncConsent.syncMode(availability: availability, consent: consentStore.state)
        self.syncMode = syncMode

        let store = Self.openStore(syncMode: syncMode, inMemory: uiTestReset)
        self.modelContainer = store.container
        // The LOCAL store beside it (issue #41): insight cache and imported Health days, never synced.
        // When the main store is only in memory this launch, so is this one.
        LocalStore.register(
            previous.map { LocalStore.container(for: $0.modelContainer) }
                ?? LocalStore.open(inMemory: uiTestReset || store.health == .memoryOnly),
            for: store.container)
        // UI-test / preview hook: show the store-health banner without having to corrupt a store.
        self.storeHealth = options.storeHealthOverride ?? store.health
        // The stores stay readable after the first unlock since boot, so iCloud sync can import in the
        // background (issue #42; `StoreFileProtection` has the reasoning).
        StoreFileProtection.apply(to: store.container)
        StoreFileProtection.apply(to: LocalStore.container(for: store.container))
        self.terminologyStore = previous?.terminologyStore ?? TerminologyStore()
        let privacy = PrivacyServices.resolve(
            carriedOver: previous.map { PrivacyServices(lock: $0.appLock, shield: $0.privacyShield) },
            options: options)
        self.appLock = privacy.lock
        self.privacyShield = privacy.shield
        self.notificationScheduler = previous?.notificationScheduler ?? SystemNotificationScheduler()
        self.checkInRouter = previous?.checkInRouter ?? CheckInRouter()
        self.exploreScatterRouter = previous?.exploreScatterRouter ?? ExploreScatterRouter()

        // Test-only deterministic SCATTER-AXES seam (Phase 16): presets `pendingScatter` so
        // `ExploreView.consumePendingScatter()` switches to Scatter mode + prefills X/Y — the SAME
        // gesture-free prefill path the deep-link uses.
        if let ids = options.scatterAxes,
           let xSeries = ExploreSeriesCatalog.all.first(where: { $0.id == ids[0] }),
           let ySeries = ExploreSeriesCatalog.all.first(where: { $0.id == ids[1] }) {
            self.exploreScatterRouter.pendingScatter = PendingScatter(x: xSeries, y: ySeries)
        }

        // Build the insights coordinator over a live `SwiftDataRepository` (D-13). A dedicated
        // `ModelContext(modelContainer)` backs the coordinator's main-actor reads/writes; the seams wrap
        // the 08-01 CRUD (daySnapshots / dismissedSignalKeys / loadCachedInsights / replaceCachedInsights).
        let insightsRepo = SwiftDataRepository(context: ModelContext(self.modelContainer))

        #if DEBUG
        // UI-test fixtures: inserted only into the in-memory `-uitest-reset` store (T-08-06).
        UITestSeeds.apply(options, to: insightsRepo)
        #endif

        self.insightsCoordinator = InsightsCoordinator(
            // The whole history is read OFF the main thread, on a context of its own (issue #39). Every
            // write in the app is saved before `dataChanged()` fires, so a fresh context sees it. Only
            // `Sendable` values (the container in, the snapshots out) cross the boundary.
            loadSnapshots: { [container = self.modelContainer] in
                try await Task.detached(priority: .userInitiated) {
                    try SwiftDataRepository(context: ModelContext(container)).daySnapshots()
                }.value
            },
            loadDismissed: { try insightsRepo.dismissedSignalKeys() },
            // The no-cycle periods and the medication names (issues #28, #30), read the same way.
            loadContext: { [container = self.modelContainer] in
                try await Task.detached(priority: .userInitiated) {
                    try SwiftDataRepository(context: ModelContext(container)).insightsContext()
                }.value
            },
            persist: { insights, computedAt, fingerprint in
                // Best-effort persist: a cache write failure must never crash the app; the next recompute
                // simply rewrites it. No health content is logged on failure (T-08-05).
                try? insightsRepo.replaceCachedInsights(insights, computedAt: computedAt,
                                                        fingerprint: fingerprint)
            },
            loadCache: { (try? insightsRepo.loadCachedInsights()) ?? [] },
            now: { Date() },
            // Route the dismiss WRITE through the coordinator's OWN repo/context (D-09/D-10) so the
            // immediately-following recompute reads the new dismissal from the same context and excludes
            // the card. A separate view-owned context would not be visible to the coordinator's reads.
            persistDismissal: { signalKey in try insightsRepo.dismissInsight(signalKey: signalKey) })

        // MARK: - HealthKit import service (DATA-05, D-09/D-12)

        // The HealthKit boundary: REAL reader on a normal launch; the deterministic fixture under a
        // `-uitest-health-*` arg, PAIRED with the in-memory `-uitest-reset` store (T-09-06) so the fixture
        // can never touch a real store. The `-denied`/`-empty` args both map to `.empty` (a denied read and
        // a granted-but-empty read are indistinguishable for reads — Pitfall 1 / SC3).
        let healthReader: HealthDataReading
        switch options.healthFixture {
        case .none:
            healthReader = SystemHealthDataReading()
        case .empty:
            healthReader = FixtureHealthDataReading(.empty)
        case .seed:
            #if DEBUG
            healthReader = FixtureHealthDataReading(UITestSeeds.healthSeedFixture())
            #else
            healthReader = SystemHealthDataReading()
            #endif
        }

        // The persist closure wraps the Repository's imported-day store. The service's `persist` is
        // `@Sendable` and runs SYNCHRONOUSLY on the `HealthImportService` actor's executor (NOT the main
        // actor), so we must NOT `MainActor.assumeIsolated` here — that would trap. Instead the DEDICATED
        // repository is confined to this box and only ever touched through the single-threaded import
        // service, so it is effectively actor-isolated. The box is `@unchecked Sendable` to cross into
        // the `@Sendable` closure (mirrors the 09-02 test seam).
        let healthRepoBox = RepoBox(SwiftDataRepository(context: ModelContext(self.modelContainer)))
        let coordinator = self.insightsCoordinator
        // 1.1.0 kept imported samples in the synced store; this version keeps imported days in the local
        // one, which starts empty. Anchors from 1.1.0 are discarded once so the first import refills it.
        let anchorStore = HealthAnchorStore()
        anchorStore.resetAnchorsIfFormatChanged()

        self.healthImportService = HealthImportService(
            reader: healthReader,
            anchorStore: anchorStore,
            persist: { domain, range, days in
                // Runs on the import-service actor's executor (single-threaded). The box's repository is
                // only ever touched here.
                try healthRepoBox.repo.replaceImportedDays(domain: domain, in: range, with: days)
            },
            recompute: {
                // D-12: fire the EXISTING Phase-8 recompute seam. The coordinator is `@MainActor`-isolated
                // and `dataChanged()` itself debounces off-main, so we hop to the main actor with a
                // fire-and-forget Task (the recompute is async by contract — no synchronous wait needed).
                Task { @MainActor in coordinator.dataChanged() }
            })
        let lock = privacy.lock
        self.widgetPublisher = WidgetPublisher(
            consent: { consentStore.state },
            isLockOn: { lock.isEnabled },
            loggedDayKeys: { [container = store.container, health = store.health] in
                // A launch that could not open the store runs on an empty one in memory: it knows
                // nothing about the days that are logged, so the widget keeps what it had.
                guard health != .memoryOnly else { return nil }
                return try? SwiftDataRepository(context: ModelContext(container)).allDayEntries().map(\.resolvedDayKey)
            })
        widgetPublisher.follow(store.container)
        widgetPublisher.refresh()
        Self.current = self
    }

    // MARK: - Consent and sync (issue #34)

    /// The sync mode the store should have now that consent (or the pending upload of an erase) may
    /// have changed.
    var wantedSyncMode: SyncMode {
        SyncConsent.syncMode(availability: accountAvailability, consent: consentStore.state)
    }

    /// Whether the store has to be reopened to follow `wantedSyncMode`. Never for a UI-test launch or
    /// an in-memory fallback store: reopening those would discard what they hold.
    var needsStoreReopen: Bool {
        !options.uiTestReset && storeHealth != .memoryOnly && wantedSyncMode != syncMode
    }

    /// A box that lets a non-`Sendable` `SwiftDataRepository` cross into the import service's `@Sendable`
    /// persist closure. Safe because the boxed `ModelContext` is touched ONLY by the single-threaded
    /// import service actor — no concurrent access. Mirrors the 09-02 test seam shape.
    private final class RepoBox: @unchecked Sendable {
        let repo: SwiftDataRepository
        init(_ repo: SwiftDataRepository) { self.repo = repo }
    }
}
