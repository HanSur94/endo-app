// Issue #46 (first slice): the logic behind the App Intents and the reminder action.
import Foundation
import SwiftData
import Testing
import UserNotifications
@testable import EndoApp

@MainActor
@Suite("Quick logging (#46)")
struct QuickLogTests {
    private let consented = ConsentState.consented(Date(timeIntervalSince1970: 1_700_000_000))

    private func context() throws -> ModelContext {
        ModelContext(try makeModelContainer(inMemory: true))
    }

    private func painReadings(_ context: ModelContext, on day: Date = .now) throws -> [Int] {
        try SwiftDataRepository(context: context).dayForm(on: day).severities
            .filter { $0.key == QuickLog.painSymptom }.map(\.value)
    }

    // MARK: Pain level

    @Test func writesTodaysPainLevel() throws {
        let context = try context()
        #expect(QuickLog.logPain(level: 6, consent: consented, context: context) == .saved(level: 6))
        #expect(try painReadings(context) == [6])
    }

    /// Saying it twice changes the day's value; it never adds a second reading.
    @Test func isAnUpsertForTheDay() throws {
        let context = try context()
        _ = QuickLog.logPain(level: 6, consent: consented, context: context)
        _ = QuickLog.logPain(level: 6, consent: consented, context: context)
        _ = QuickLog.logPain(level: 3, consent: consented, context: context)
        #expect(try painReadings(context) == [3])
        let all = try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>())
        #expect(all.count == 1, "One reading for the day, however often it is said.")
    }

    /// Only the pain value changes: what else was logged for the day stays.
    @Test func leavesTheRestOfTheDayAlone() throws {
        let context = try context()
        let repo = SwiftDataRepository(context: context)
        try repo.upsertSymptom(type: .fatigue, severity: 4, on: .now)
        _ = QuickLog.logPain(level: 8, consent: consented, context: context)
        let form = try repo.dayForm(on: .now)
        #expect(form.severities[.fatigue] == 4)
        #expect(form.severities[QuickLog.painSymptom] == 8)
    }

    @Test func anotherDayIsAnotherValue() throws {
        let context = try context()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        _ = QuickLog.logPain(level: 2, consent: consented, context: context, on: yesterday)
        _ = QuickLog.logPain(level: 7, consent: consented, context: context)
        #expect(try painReadings(context, on: yesterday) == [2])
        #expect(try painReadings(context) == [7])
    }

    @Test(arguments: [(-3, 0), (0, 0), (10, 10), (14, 10)])
    func levelIsKeptBetween0And10(spoken: Int, stored: Int) throws {
        let context = try context()
        #expect(QuickLog.logPain(level: spoken, consent: consented, context: context) == .saved(level: stored))
        #expect(try painReadings(context) == [stored])
    }

    // MARK: Consent

    /// Without consent nothing is written, and the user is told why.
    @Test func refusesWithoutConsent_andWritesNothing() throws {
        let context = try context()
        #expect(QuickLog.logPain(level: 6, consent: .notConsented, context: context) == .refused(.noConsent))
        #expect(try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()).isEmpty)
        #expect(QuickLog.Refusal.noConsent.message == QuickLogCopy.refusedNoConsent)
    }

    @Test func refusesWhenTheStoreIsNotThere() {
        #expect(QuickLog.logPain(level: 6, consent: consented, context: nil) == .refused(.notReady))
    }

    // MARK: "Log today"

    @Test func logTodayAsksForTheCheckIn_onlyWithConsent() {
        let router = CheckInRouter()
        #expect(QuickLog.openCheckIn(consent: .notConsented, router: router) == false)
        #expect(router.presentCheckIn == false, "Before consent the check-in must not be queued up.")
        #expect(QuickLog.openCheckIn(consent: consented, router: router) == true)
        #expect(router.presentCheckIn == true)
        #expect(QuickLog.openCheckIn(consent: consented, router: nil) == false)
    }

    // MARK: Intents and phrases

    @Test func painLevelsAreZeroToTen() {
        #expect(PainLevel.allCases.map(\.rawValue) == Array(0...10))
        #expect(Set(PainLevel.caseDisplayRepresentations.keys) == Set(PainLevel.allCases))
    }

    /// Every phrase exists in German, and both languages name the app (a phrase without the app's name
    /// is rejected by the system).
    @Test func shortcutPhrasesHaveGerman() throws {
        let url = try L10nSourceRegistry.repoRoot()
            .appendingPathComponent("Sources/EndoApp/Resources/AppShortcuts.xcstrings")
        let entries = try L10nSourceRegistry.catalogEntries(url)
        #expect(entries.count == 4)
        for entry in entries {
            let german = try #require(entry.values[.de])
            #expect(entry.key.contains("${applicationName}"))
            #expect(german.contains("${applicationName}"))
            #expect(entry.key.contains("${level}") == german.contains("${level}"))
        }
    }

    // MARK: The reminder's action

    @Test func reminderHasOneForegroundAction() {
        let category = ReminderCategory.make()
        #expect(category.identifier == ReminderCategory.identifier)
        #expect(category.actions.map(\.identifier) == [ReminderCategory.logNowAction])
        #expect(category.actions.first?.options.contains(.foreground) == true, "It has to open the app.")
        #expect(category.actions.first?.title == QuickLogCopy.reminderAction)
    }

    @Test func tapAndActionOpenTheCheckIn_dismissalAndOtherNotificationsDoNot() {
        #expect(ReminderCategory.opensCheckIn(actionIdentifier: UNNotificationDefaultActionIdentifier, deepLink: "checkin"))
        #expect(ReminderCategory.opensCheckIn(actionIdentifier: ReminderCategory.logNowAction, deepLink: "checkin"))
        #expect(!ReminderCategory.opensCheckIn(actionIdentifier: UNNotificationDismissActionIdentifier, deepLink: "checkin"))
        #expect(!ReminderCategory.opensCheckIn(actionIdentifier: ReminderCategory.logNowAction, deepLink: nil))
        #expect(!ReminderCategory.opensCheckIn(actionIdentifier: UNNotificationDefaultActionIdentifier, deepLink: "other"))
    }

    @Test func copyIsPlain() {
        for text in QuickLogCopy.auditableStrings {
            #expect(!text.isEmpty)
            for verb in ClaimsPolicy.forbiddenVerbs { #expect(!text.lowercased().contains(verb.lowercased()), "\(text)") }
        }
    }
}
