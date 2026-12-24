// The app's half of the Home Screen widget (issue #46): keeps the small file the widget reads
// (`WidgetSnapshot`) in step with the log, the consent and the app lock.
//
// The file is rebuilt from the store each time, never edited, so it cannot drift. It is removed when
// the widget must not say anything: no consent, the app lock is on, nothing logged (which is also the
// state after "Erase all data").
import CoreData
import Foundation
import SwiftData
import UIKit
import WidgetKit

@MainActor
final class WidgetPublisher {
    private let store: WidgetSnapshotStore
    private let consent: () -> ConsentState
    private let isLockOn: () -> Bool
    /// The day keys of all logged days; `nil` when they cannot be read right now.
    private let loggedDayKeys: () -> [String]?
    private let reloadWidget: () -> Void
    private var pendingRefresh: Task<Void, Never>?

    init(
        store: WidgetSnapshotStore = .shared,
        consent: @escaping () -> ConsentState,
        isLockOn: @escaping () -> Bool,
        loggedDayKeys: @escaping () -> [String]?,
        reloadWidget: @escaping () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetSchedule.kind) }
    ) {
        self.store = store
        self.consent = consent
        self.isLockOn = isLockOn
        self.loggedDayKeys = loggedDayKeys
        self.reloadWidget = reloadWidget
    }

    // MARK: - What the widget may know

    /// Consent and the app lock decide whether the widget may show anything about the log.
    static func mayShow(consent: ConsentState, isLockOn: Bool) -> Bool {
        guard case .consented = consent else { return false }
        return !isLockOn
    }

    /// The snapshot for these logged days, or `nil` when no day up to today is logged. The run is
    /// counted by `LoggingProgress`, the same code the app's own screens use.
    static func snapshot(loggedDayKeys: [String], now: Date, calendar: Calendar = .current) -> WidgetSnapshot? {
        let today = DayKey.key(for: now, calendar: calendar)
        let keys = loggedDayKeys.filter { $0 <= today && DayKey.date(for: $0, calendar: calendar) != nil }
        guard let last = keys.max(), let lastDay = DayKey.date(for: last, calendar: calendar) else { return nil }
        let run = LoggingProgress(
            dates: keys.compactMap { DayKey.date(for: $0, calendar: calendar) }, today: lastDay, calendar: calendar)
        return WidgetSnapshot(lastLoggedDayKey: last, runLength: run.currentStreak)
    }

    /// Bring the file up to date, and have the widget drawn again if it changed (or `forceReload`).
    func refresh(now: Date = .now, calendar: Calendar = .current, forceReload: Bool = false) {
        let old = store.read()
        var new: WidgetSnapshot?
        if Self.mayShow(consent: consent(), isLockOn: isLockOn()) {
            guard let keys = loggedDayKeys() else { return }   // not readable now: keep what is there
            new = Self.snapshot(loggedDayKeys: keys, now: now, calendar: calendar)
        }
        // `nil` is always written: a file that cannot be decoded reads as `nil` too and has to go.
        if new != old || new == nil { store.write(new) }
        if new != old || forceReload { reloadWidget() }
    }

    // MARK: - When

    /// Follow every change of `container`: a save anywhere in the app (check-in, editor, delete, erase,
    /// restore, shortcut, reminder action), entries arriving from iCloud, and the app coming to the front
    /// or the day or time zone changing. Consent and the app lock are followed by `EndoAppApp`.
    func follow(_ container: ModelContainer) {
        let center = NotificationCenter.default
        let followed = ObjectIdentifier(container)
        // Delivered on the main queue; `assumeIsolated` states that for the compiler.
        _ = center.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] note in
            guard let context = note.object as? ModelContext,
                  ObjectIdentifier(context.container) == followed else { return }
            MainActor.assumeIsolated { self?.refresh() }
        }
        _ = center.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSoon() }
        }
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification] {
            _ = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh(forceReload: true) }
            }
        }
    }

    /// An iCloud import arrives as a burst of changes: refresh once it has settled.
    private func refreshSoon() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}
