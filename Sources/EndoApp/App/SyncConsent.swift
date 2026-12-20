// What consent means for iCloud sync (issue #34).
//
// The entries are mirrored to the user's private iCloud database only while consent is given. Without
// consent the store is opened local-only: nothing is uploaded and nothing is downloaded. 1.1.0 kept
// mirroring after consent was withdrawn (and started mirroring before it was first given).
//
// One exception, and only for a short time: "Withdraw and erase all data" deletes the entries and
// then withdraws consent. The deletions still have to reach iCloud and the other devices, so sync
// stays on until iCloud has confirmed an upload that started after the erase — or seven days have
// passed — and is switched off then.
import CoreData
import Foundation

enum SyncConsent {

    private static let eraseUploadKey = "consent.eraseUploadPendingSince"
    /// How long the upload of an erase is waited for before sync is switched off regardless.
    static let eraseUploadGrace: TimeInterval = 7 * 86_400

    /// When an erase-and-withdraw was made whose deletions may not have reached iCloud yet.
    static func eraseUploadPendingSince(defaults: UserDefaults = .standard, now: Date = .now) -> Date? {
        guard let since = defaults.object(forKey: eraseUploadKey) as? Date else { return nil }
        guard since <= now, now.timeIntervalSince(since) < eraseUploadGrace else { return nil }
        return since
    }

    static func markEraseUploadPending(defaults: UserDefaults = .standard, now: Date = .now) {
        defaults.set(now, forKey: eraseUploadKey)
    }

    static func clearEraseUpload(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: eraseUploadKey)
    }

    /// The sync mode the store should be opened with right now.
    static func syncMode(
        availability: any AccountAvailability,
        consent: ConsentState,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> SyncMode {
        var consented = false
        if case .consented = consent { consented = true }
        return SyncMode.resolve(
            availability, consented: consented,
            eraseUploadPending: eraseUploadPendingSince(defaults: defaults, now: now) != nil)
    }

    /// Whether `notification` (an `NSPersistentCloudKitContainer.eventChangedNotification`) reports a
    /// successful upload that started after `since`.
    static func isFinishedUpload(_ notification: Notification, startedAfter since: Date) -> Bool {
        guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event else { return false }
        return isFinishedUpload(isExport: event.type == .export, succeeded: event.succeeded,
                                start: event.startDate, end: event.endDate, startedAfter: since)
    }

    /// The rule behind `isFinishedUpload(_:startedAfter:)`, on plain values (unit-tested).
    static func isFinishedUpload(isExport: Bool, succeeded: Bool, start: Date, end: Date?, startedAfter since: Date) -> Bool {
        isExport && succeeded && end != nil && start >= since
    }
}
