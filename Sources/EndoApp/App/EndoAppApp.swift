// Requirement: D-22 composition root + ONBD-01 consent gate as the app root + D-16 deep-link wiring.
import CoreData
import EndoInsights
import SwiftUI
import UserNotifications

/// The composition root (D-22) of OpenEndo.
///
/// Builds `AppDependencies` (the SwiftData `ModelContainer` behind the `SyncMode` flag — `.none`
/// local-only by default — the `ConsentStore`, the `NotificationScheduler`, and the `CheckInRouter`),
/// injects them into the SwiftUI Environment, and renders `AppGate` as the root so the entire app is
/// consent-gated (ONBD-01). No health record is reachable before consent because the logging UI
/// (`HomeView`) lives only in `AppGate`'s `.consented` branch.
///
/// DEEP-LINK (D-16, CHCK-01): the app sets a `UNUserNotificationCenterDelegate` early. When a reminder
/// is tapped, the delegate reads `userInfo["deepLink"] == "checkin"`, hops to the main actor, and flips
/// the injected `CheckInRouter`. The consented-branch UI (`HomeView`) then presents `DailyCheckInView`
/// — so a deep-link can NEVER surface health UI before consent (T-03-14).
@main
struct EndoAppApp: App {
    @State private var dependencies: AppDependencies
    /// Counts store reopenings (issue #34): the screens are rebuilt on the new store.
    @State private var storeGeneration = 0
    /// The notification delegate — retained for the app's lifetime; set as the UN center delegate at
    /// init so a tap-to-launch deep-link is captured.
    private let notificationDelegate: CheckInNotificationDelegate

    init() {
        // The insights package writes its own sentences and series names. Tell it the app language
        // FIRST: `AppDependencies` already reads the series catalog.
        InsightLanguage.appDefault = AppLanguage.insights
        let deps = AppDependencies()
        _dependencies = State(initialValue: deps)
        let delegate = CheckInNotificationDelegate(router: deps.checkInRouter)
        self.notificationDelegate = delegate
        // Set the delegate EARLY (composition root) so a notification that launched the app is routed.
        UNUserNotificationCenter.current().delegate = delegate
        // The daily reminder's "Log now" action (issue #46).
        UNUserNotificationCenter.current().setNotificationCategories([ReminderCategory.make()])
    }

    var body: some Scene {
        WindowGroup {
            // The app lock and the app-switcher cover sit OUTSIDE everything that is rebuilt when the
            // store is reopened (`.id(storeGeneration)`), so a reopen never lifts the lock (issue #42).
            PrivacyGate(lock: dependencies.appLock, shield: dependencies.privacyShield) {
            AppGate()
                .environment(\.consentStore, dependencies.consentStore)
                .environment(\.appLock, dependencies.appLock)
                .environment(\.terminologyStore, dependencies.terminologyStore)
                .environment(\.notificationScheduler, dependencies.notificationScheduler)
                .environment(\.accountAvailability, dependencies.accountAvailability)
                .environment(\.checkInRouter, dependencies.checkInRouter)
                .environment(\.exploreScatterRouter, dependencies.exploreScatterRouter)
                .environment(\.insightsCoordinator, dependencies.insightsCoordinator)
                .environment(\.healthImportService, dependencies.healthImportService)
                .environment(\.uiTestScrubDay, dependencies.uiTestScrubDay)
                .environment(\.storeHealth, dependencies.storeHealth)
                .modelContainer(dependencies.modelContainer)
                .id(storeGeneration)
                // Consent decides whether the store is mirrored to iCloud (issue #34): giving or
                // withdrawing it reopens the store in the matching mode.
                .onChange(of: dependencies.consentStore.state) { _, _ in
                    // First: without consent the widget forgets the log at once (issue #46).
                    dependencies.widgetPublisher.refresh()
                    followConsent()
                }
                .onChange(of: dependencies.appLock.isEnabled) { _, _ in dependencies.widgetPublisher.refresh() }
                // A tap on the Home Screen widget. Without consent only the app opens (`QuickLog`).
                .onOpenURL { url in
                    guard WidgetLink.opensCheckIn(url) else { return }
                    QuickLog.openCheckIn(consent: dependencies.consentStore.state, router: dependencies.checkInRouter)
                }
                .onReceive(
                    NotificationCenter.default.publisher(for: NSPersistentCloudKitContainer.eventChangedNotification)
                        .receive(on: RunLoop.main)
                ) { notification in
                    // "Withdraw and erase": once iCloud has taken the deletions, sync is switched off.
                    guard let since = SyncConsent.eraseUploadPendingSince(),
                          SyncConsent.isFinishedUpload(notification, startedAfter: since) else { return }
                    SyncConsent.clearEraseUpload()
                    followConsent()
                }
            }
        }
    }

    /// Reopen the store when consent changed whether it is synced. The consent store, the routers and
    /// the local store carry over; everything built on the store is created again.
    private func followConsent() {
        guard dependencies.needsStoreReopen else { return }
        dependencies = AppDependencies(options: dependencies.options, replacing: dependencies)
        storeGeneration += 1
    }
}

/// The `UNUserNotificationCenterDelegate` (D-16). On a reminder tap it reads the non-sensitive
/// `deepLink` token from `userInfo` and flips the `CheckInRouter` so the consented-branch UI presents
/// the check-in sheet. The delegate carries NO health data — only the intent flag (T-03-17).
final class CheckInNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    private let router: CheckInRouter
    /// The today-suppression marker (CR-01). Read at delivery so a day already logged drops today's
    /// banner via `shouldFireToday(...)` — WITHOUT deleting the repeating registration (which would
    /// silently kill reminders forever). Tomorrow's occurrence still fires.
    private let suppressionStore: ReminderSuppressionStore

    init(router: CheckInRouter, suppressionStore: ReminderSuppressionStore = ReminderSuppressionStore()) {
        self.router = router
        self.suppressionStore = suppressionStore
        super.init()
    }

    /// Called when the user taps a notification (nonisolated under Swift 6). We read the deep-link
    /// token off the main actor, then hop to the main actor to mutate the `@MainActor` router state.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let deepLink = response.notification.request.content.userInfo["deepLink"] as? String
        // A tap on the reminder or on its "Log now" action (issue #46); a swipe-away opens nothing.
        if ReminderCategory.opensCheckIn(actionIdentifier: response.actionIdentifier, deepLink: deepLink) {
            // Hop to the main actor: the router is `@MainActor`-isolated and drives SwiftUI state.
            // Capture the router into a local so the task closure does NOT capture task-isolated `self`
            // (Swift 6 sending-self data-race guard) — the `@MainActor` reference crosses safely.
            let router = self.router
            Task { @MainActor in
                router.presentCheckIn = true
            }
        }
        // "Same as yesterday" (issue #46) runs without opening the app. iOS may suspend the app as soon as
        // the handler is called, so it is called when the work is done.
        if ReminderCategory.copiesYesterday(actionIdentifier: response.actionIdentifier, deepLink: deepLink) {
            nonisolated(unsafe) let done = completionHandler
            Task { @MainActor in
                await Self.copyYesterday()
                done()
            }
            return
        }
        completionHandler()
    }

    /// Copy yesterday's medication, sleep and activity to today. When something was copied, today is
    /// logged: its remaining reminders go, as after a check-in.
    @MainActor
    private static func copyYesterday() async {
        guard let dependencies = AppDependencies.current else { return }
        let outcome = QuickLog.copyYesterday(
            consent: dependencies.consentStore.state,
            context: dependencies.modelContainer.mainContext,
            dataChanged: { dependencies.insightsCoordinator.dataChanged() })
        if case .copied = outcome { await dependencies.notificationScheduler.cancelToday() }
    }

    /// Present reminders as a banner even while the app is foregrounded (so a foreground reminder is
    /// still visible). No health content is shown — only the gentle ReminderCopy title/body.
    ///
    /// D-19b auto-suppress (CR-01): a reminder for a day ALREADY logged is dropped here
    /// (`completionHandler([])`) instead of removing the repeating registration. The repeating
    /// trigger therefore survives and fires again tomorrow — only TODAY's banner is suppressed.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isReminder = (notification.request.content.userInfo["deepLink"] as? String) == "checkin"
        if isReminder, !suppressionStore.shouldPresent() {
            completionHandler([])   // today already logged — suppress this occurrence only
            return
        }
        completionHandler([.banner, .sound])
    }
}
