// Issue #34 — sync follows consent: the store is mirrored to iCloud only while consent is given, with
// one short exception so a "withdraw and erase" can still upload its deletions.
import Testing
import Foundation
@testable import EndoApp

@Suite("Sync follows consent")
struct SyncConsentTests {

    private let iCloud = StubAccountAvailability(isICloudAvailable: true)
    private let noICloud = StubAccountAvailability(isICloudAvailable: false)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func defaults() -> UserDefaults { UserDefaults(suiteName: "sync-consent-\(UUID().uuidString)")! }

    @Test func withoutConsentTheStoreIsLocalOnly() {
        #expect(SyncMode.resolve(iCloud, consented: false) == .localOnly)
        #expect(SyncMode.resolve(iCloud, consented: true) == .cloudKit)
        #expect(SyncMode.resolve(noICloud, consented: true) == .localOnly)
        #expect(SyncMode.resolve(noICloud, consented: false, eraseUploadPending: true) == .localOnly)
    }

    @Test func consentStateDecidesTheMode() {
        let store = defaults()
        #expect(SyncConsent.syncMode(availability: iCloud, consent: .notConsented, defaults: store, now: now) == .localOnly)
        #expect(SyncConsent.syncMode(availability: iCloud, consent: .consented(now), defaults: store, now: now) == .cloudKit)
    }

    @Test func anEraseKeepsSyncOnUntilItIsUploadedOrSevenDaysPassed() {
        let store = defaults()
        SyncConsent.markEraseUploadPending(defaults: store, now: now)

        // Consent is withdrawn, but the deletions have not reached iCloud yet.
        #expect(SyncConsent.syncMode(availability: iCloud, consent: .notConsented, defaults: store, now: now.addingTimeInterval(60)) == .cloudKit)
        #expect(SyncConsent.eraseUploadPendingSince(defaults: store, now: now.addingTimeInterval(60)) == now)

        // After seven days sync is off regardless.
        let later = now.addingTimeInterval(SyncConsent.eraseUploadGrace + 1)
        #expect(SyncConsent.syncMode(availability: iCloud, consent: .notConsented, defaults: store, now: later) == .localOnly)

        // Once the upload is confirmed the marker is cleared and sync is off at once.
        SyncConsent.clearEraseUpload(defaults: store)
        #expect(SyncConsent.syncMode(availability: iCloud, consent: .notConsented, defaults: store, now: now.addingTimeInterval(60)) == .localOnly)
    }

    @Test func aClockSetBackDoesNotKeepSyncOnForever() {
        let store = defaults()
        SyncConsent.markEraseUploadPending(defaults: store, now: now)
        #expect(SyncConsent.eraseUploadPendingSince(defaults: store, now: now.addingTimeInterval(-3600)) == nil)
    }

    @Test func onlyASuccessfulUploadStartedAfterTheEraseCounts() {
        let after = now.addingTimeInterval(5)
        #expect(SyncConsent.isFinishedUpload(isExport: true, succeeded: true, start: after, end: after.addingTimeInterval(2), startedAfter: now))
        // Still running, failed, a download, or started before the erase: not yet.
        #expect(!SyncConsent.isFinishedUpload(isExport: true, succeeded: false, start: after, end: nil, startedAfter: now))
        #expect(!SyncConsent.isFinishedUpload(isExport: true, succeeded: false, start: after, end: after, startedAfter: now))
        #expect(!SyncConsent.isFinishedUpload(isExport: false, succeeded: true, start: after, end: after, startedAfter: now))
        #expect(!SyncConsent.isFinishedUpload(isExport: true, succeeded: true, start: now.addingTimeInterval(-5), end: after, startedAfter: now))
        #expect(!SyncConsent.isFinishedUpload(Notification(name: .init("other")), startedAfter: now))
    }
}
