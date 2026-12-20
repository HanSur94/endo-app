// Quick logging from outside the app (issue #46, first slice): the logic behind the two App Intents
// and the reminder's notification action. Plain functions, so the tests need neither Siri nor the
// Shortcuts app.
//
// CONSENT comes first. Without the user's consent the app stores no health data (ONBD-01), and a
// shortcut is no way round that: the pain intent refuses and says why, and "Log today" only opens the
// app, which then shows the welcome and consent screens as usual.
import Foundation
import SwiftData

@MainActor
enum QuickLog {

    enum Refusal: Equatable {
        /// The user has not agreed to the storage of their log (or has withdrawn).
        case noConsent
        /// The app's store is not there (should not happen once the app has started).
        case notReady
        /// The store refused the write.
        case failed

        var message: String {
            switch self {
            case .noConsent: return QuickLogCopy.refusedNoConsent
            case .notReady, .failed: return QuickLogCopy.refusedFailed
            }
        }
    }

    enum PainOutcome: Equatable {
        case saved(level: Int)
        case refused(Refusal)
    }

    /// The symptom "pain level" is written to: the app's general pain entry, the first row of the
    /// check-in.
    nonisolated static let painSymptom = SymptomType.pelvicPain

    /// Write today's pain level. One value per day: saying it twice changes the day's value, it does not
    /// add a second one (`upsertSymptom`). Nothing else of the day is touched.
    static func logPain(
        level: Int, consent: ConsentState, context: ModelContext?, on day: Date = .now
    ) -> PainOutcome {
        guard case .consented = consent else { return .refused(.noConsent) }
        guard let context else { return .refused(.notReady) }
        let clamped = min(max(level, 0), 10)
        do {
            try SwiftDataRepository(context: context).upsertSymptom(type: painSymptom, severity: clamped, on: day)
        } catch {
            return .refused(.failed)
        }
        return .saved(level: clamped)
    }

    /// Ask the app to show today's check-in. Without consent only the app opens (returns `false`).
    @discardableResult
    static func openCheckIn(consent: ConsentState, router: CheckInRouter?) -> Bool {
        guard case .consented = consent, let router else { return false }
        router.presentCheckIn = true
        return true
    }
}

enum QuickLogCopy {
    static let refusedNoConsent = String(localized: "OpenEndo is not set up yet. Open the app and agree to keeping your log first.")
    static let refusedFailed = String(localized: "That could not be saved. Open OpenEndo and try again.")
    static func saved(_ level: Int) -> String {
        String(localized: "Saved for today: \(QuickLog.painSymptom.plainLabel), \(level) of 10.")
    }
    /// The action on the daily reminder.
    static let reminderAction = String(localized: "Log now")

    static var auditableStrings: [String] {
        [refusedNoConsent, refusedFailed, saved(6), reminderAction]
    }
}
