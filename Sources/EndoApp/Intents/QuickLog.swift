// Quick logging from outside the app (issue #46): the logic behind the two App Intents and the
// reminder's notification actions. Plain functions, so the tests need neither Siri nor the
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

    // MARK: - "Same as yesterday"

    /// What "Same as yesterday" may carry over: the things that tend to stay the same from day to day.
    /// Symptoms, pain, bleeding, mood, stress, feelings, food and the note are what happened on ONE day;
    /// copying them would invent a health record. They have no case here, so they cannot be copied.
    enum DailyRoutine: CaseIterable {
        case medication, sleep, activity
    }

    enum CopyOutcome: Equatable {
        case copied(Set<DailyRoutine>)
        /// Yesterday has none of the three, or today already has its own. Nothing was written.
        case nothingToCopy
        case refused(Refusal)
    }

    /// Copy yesterday's medication, sleep and activity to today, for the reminder's action. The same
    /// button in the check-in fills in the form, where the user sees and corrects it before saving. Here
    /// nobody looks, so it is more careful: whatever today already has stays, typed in OR imported from
    /// Apple Health (a copied night would otherwise win over the measured one), and medications that were
    /// removed since are left out.
    ///
    /// `dataChanged` is called once, and only when something was written.
    static func copyYesterday(
        consent: ConsentState, context: ModelContext?, now: Date = .now, calendar: Calendar = .current,
        dataChanged: () -> Void
    ) -> CopyOutcome {
        guard case .consented = consent else { return .refused(.noConsent) }
        guard let context else { return .refused(.notReady) }
        let repo = SwiftDataRepository(context: context, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: today) else { return .refused(.failed) }
        var copied: Set<DailyRoutine> = []
        do {
            guard let yesterday = try repo.factorDay(on: dayBefore) else { return .nothingToCopy }
            let present = routines(
                in: try repo.factorDay(on: today),
                importedDomains: Set(try repo.importedDays(on: today).map(\.domainRaw)))
            let medications = Set(try repo.savedMedications().map(\.id)).intersection(yesterday.medicationsTaken)

            try repo.saveTogether {
                if !present.contains(.medication), !medications.isEmpty || yesterday.tookPRN {
                    for id in medications { try repo.setMedicationTaken(medID: id, taken: true, on: today) }
                    if yesterday.tookPRN { try repo.setPRN(true, on: today) }
                    copied.insert(.medication)
                }
                if !present.contains(.sleep), yesterday.sleepHours != nil || yesterday.sleepQuality != nil {
                    try repo.setSleep(hours: yesterday.sleepHours, quality: yesterday.sleepQuality, on: today)
                    copied.insert(.sleep)
                }
                if !present.contains(.activity), let type = yesterday.activityType {
                    try repo.setActivity(
                        type: type, minutes: yesterday.activityMinutes, intensity: yesterday.activityIntensity,
                        on: today)
                    copied.insert(.activity)
                }
                // Today now has an entry: it shows in the history and counts as logged, as after a check-in.
                if !copied.isEmpty { try repo.checkInMarker(on: today) }
            }
        } catch {
            return .refused(.failed)
        }
        guard !copied.isEmpty else { return .nothingToCopy }
        dataChanged()
        return .copied(copied)
    }

    /// Which of the three a day already has: logged by hand, or imported from Apple Health.
    private static func routines(in day: FactorDay?, importedDomains: Set<String>) -> Set<DailyRoutine> {
        var present: Set<DailyRoutine> = []
        if let day {
            if !day.medicationsTaken.isEmpty || day.tookPRN { present.insert(.medication) }
            if day.sleepHours != nil || day.sleepQuality != nil { present.insert(.sleep) }
            if day.activityType != nil { present.insert(.activity) }
        }
        if importedDomains.contains(HealthDomain.sleep.rawValue) { present.insert(.sleep) }
        if importedDomains.contains(HealthDomain.workouts.rawValue) { present.insert(.activity) }
        return present
    }

    // MARK: - "Log today"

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
    /// Settings, under the reminders: what the reminder's second action does and does not do.
    static let sameAsYesterdayNote = String(localized:
        "\u{201C}Same as yesterday\u{201D} on the reminder copies yesterday's medication, sleep and activity to today. Symptoms, bleeding and feelings are never copied.")

    static var auditableStrings: [String] {
        [refusedNoConsent, refusedFailed, saved(6), reminderAction, sameAsYesterdayNote]
    }
}
