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

    /// "Log now" opens the app. "Same as yesterday" does not, and writes to the log, so it needs the
    /// device unlocked.
    @Test func reminderHasTwoActions() throws {
        let category = ReminderCategory.make()
        #expect(category.identifier == ReminderCategory.identifier)
        #expect(category.actions.map(\.identifier)
            == [ReminderCategory.logNowAction, ReminderCategory.sameAsYesterdayAction])
        let logNow = try #require(category.actions.first)
        #expect(logNow.options.contains(.foreground) == true, "It has to open the app.")
        #expect(logNow.title == QuickLogCopy.reminderAction)
        let same = try #require(category.actions.last)
        #expect(!same.options.contains(.foreground))
        #expect(same.options.contains(.authenticationRequired))
        #expect(same.title == CheckInCopy.sameAsYesterday)
    }

    @Test func onlyTheRemindersOwnActionCopiesYesterday() {
        let same = ReminderCategory.sameAsYesterdayAction
        #expect(ReminderCategory.copiesYesterday(actionIdentifier: same, deepLink: "checkin"))
        #expect(!ReminderCategory.copiesYesterday(actionIdentifier: same, deepLink: nil))
        #expect(!ReminderCategory.copiesYesterday(actionIdentifier: ReminderCategory.logNowAction, deepLink: "checkin"))
        #expect(!ReminderCategory.copiesYesterday(
            actionIdentifier: UNNotificationDefaultActionIdentifier, deepLink: "checkin"))
        #expect(!ReminderCategory.opensCheckIn(actionIdentifier: same, deepLink: "checkin"), "It must not open the app.")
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

@MainActor
@Suite("Same as yesterday, from the reminder (#46)")
struct SameAsYesterdayTests {
    private let consented = ConsentState.consented(Date(timeIntervalSince1970: 1_700_000_000))
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 20))! }
    private var yesterday: Date { calendar.date(byAdding: .day, value: -1, to: now)! }

    private func repository() throws -> SwiftDataRepository {
        SwiftDataRepository(context: ModelContext(try makeModelContainer(inMemory: true)), calendar: calendar)
    }

    /// Runs the action and returns its outcome and how often the insights were told.
    private func run(_ repo: SwiftDataRepository, consent: ConsentState? = nil) -> (QuickLog.CopyOutcome, Int) {
        var told = 0
        let outcome = QuickLog.copyYesterday(
            consent: consent ?? consented, context: repo.context, now: now, calendar: calendar,
            dataChanged: { told += 1 })
        return (outcome, told)
    }

    /// A day with everything a day can have. Returns the medication that was taken.
    @discardableResult
    private func logFullDay(_ repo: SwiftDataRepository, on day: Date) throws -> UUID {
        let med = try repo.addMedication(name: "Med A", note: nil)
        try repo.setMedicationTaken(medID: med, taken: true, on: day)
        try repo.setPRN(true, on: day)
        try repo.setSleep(hours: 7.5, quality: SleepQuality.allCases.first, on: day)
        try repo.setActivity(type: ActivityType.allCases.first, minutes: 30, intensity: .medium, on: day)
        try repo.upsertSymptom(type: .pelvicPain, severity: 8, on: day)
        try repo.setPainPoint(region: try #require(BodyRegion.allCases.first), severity: 7, on: day)
        try repo.setBleeding(intensity: FlowIntensity.allCases.first, clots: true, on: day)
        try repo.setFood(tags: [.dairy], freeText: "soup", on: day)
        try repo.setStress(6, on: day)
        try repo.setMood(2, on: day)
        try repo.setEmotions([try #require(EmotionTag.allCases.first)], on: day)
        try repo.setNote("a note", on: day)
        return med
    }

    @Test func copiesMedicationSleepAndActivity_andNothingElse() throws {
        let repo = try repository()
        let med = try logFullDay(repo, on: yesterday)
        let before = try repo.dayForm(on: yesterday)

        let (outcome, told) = run(repo)
        #expect(outcome == .copied([.medication, .sleep, .activity]))
        #expect(told == 1)

        // Everything not named here has to be as empty as on a day without entries.
        var expected = DayForm()
        expected.medsTaken = [med]
        expected.tookPRN = true
        expected.sleepHours = 7.5
        expected.sleepHoursSet = true
        expected.sleepQuality = SleepQuality.allCases.first
        expected.activityType = ActivityType.allCases.first
        expected.activityMinutes = 30
        expected.activityIntensity = .medium
        expected.hasExistingLog = true
        #expect(try repo.dayForm(on: now) == expected)
        #expect(try repo.symptomReadings(on: now).isEmpty)
        #expect(try repo.painPoints(on: now).isEmpty)
        #expect(try repo.bleedingEvents(on: now).isEmpty)
        #expect(try repo.dayForm(on: yesterday) == before, "Yesterday is only read.")
        #expect(try repo.dayEntry(on: now) != nil, "The day shows in the history and counts as logged.")
    }

    @Test func refusesWithoutConsent_andWritesNothing() throws {
        let repo = try repository()
        try logFullDay(repo, on: yesterday)
        let (outcome, told) = run(repo, consent: .notConsented)
        #expect(outcome == .refused(.noConsent))
        #expect(told == 0)
        #expect(try repo.dayForm(on: now) == DayForm())
    }

    @Test func refusesWhenTheStoreIsNotThere() {
        let outcome = QuickLog.copyYesterday(consent: consented, context: nil, dataChanged: { Issue.record("told") })
        #expect(outcome == .refused(.notReady))
    }

    /// What today already has stays as it is; only the gaps are filled.
    @Test func neverOverwritesWhatIsLoggedToday() throws {
        let repo = try repository()
        try logFullDay(repo, on: yesterday)
        let other = try repo.addMedication(name: "Med B", note: nil)
        try repo.setMedicationTaken(medID: other, taken: true, on: now)
        try repo.setSleep(hours: 4, quality: nil, on: now)
        try repo.upsertSymptom(type: .fatigue, severity: 3, on: now)

        #expect(run(repo).0 == .copied([.activity]))
        let today = try repo.dayForm(on: now)
        #expect(today.medsTaken == [other])
        #expect(!today.tookPRN)
        #expect(today.sleepHours == 4)
        #expect(today.sleepQuality == nil)
        #expect(today.severities == [.fatigue: 3])
        #expect(today.activityType == ActivityType.allCases.first)
    }

    @Test func todayComplete_isNothingToCopy() throws {
        let repo = try repository()
        try logFullDay(repo, on: yesterday)
        _ = run(repo)
        let (outcome, told) = run(repo)
        #expect(outcome == .nothingToCopy, "Doing it twice changes nothing.")
        #expect(told == 0)
        #expect(try repo.factorReadings(on: now).count == 4)
    }

    /// Hours measured by Apple Health for today count as today's: a copied value would win over them.
    @Test func leavesDaysImportedFromHealthAlone() throws {
        let repo = try repository()
        try logFullDay(repo, on: yesterday)
        let row = LocalSchema.HealthDayRecord(dayKey: repo.key(now), domainRaw: HealthDomain.sleep.rawValue)
        row.sleepHours = 5
        repo.local.insert(row)
        try repo.local.save()
        #expect(run(repo).0 == .copied([.medication, .activity]))
        #expect(try repo.factorDay(on: now)?.sleepHours == nil)
    }

    @Test func emptyYesterday_doesNothing() throws {
        let repo = try repository()
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: now)!
        try logFullDay(repo, on: twoDaysAgo)
        let (outcome, told) = run(repo)
        #expect(outcome == .nothingToCopy)
        #expect(told == 0)
        #expect(try repo.dayEntry(on: now) == nil, "No empty entry, so the reminder stays useful.")
    }

    @Test func yesterdayWithSymptomsOnly_doesNothing() throws {
        let repo = try repository()
        try repo.upsertSymptom(type: .pelvicPain, severity: 8, on: yesterday)
        try repo.setMood(2, on: yesterday)
        try repo.setFood(tags: [.dairy], freeText: nil, on: yesterday)
        #expect(run(repo).0 == .nothingToCopy)
        #expect(try repo.dayForm(on: now) == DayForm())
    }

    /// A medication the user has removed in Settings since is not ticked again.
    @Test func removedMedicationsAreNotCopied() throws {
        let repo = try repository()
        let med = try repo.addMedication(name: "Med A", note: nil)
        try repo.setMedicationTaken(medID: med, taken: true, on: yesterday)
        try repo.archiveMedication(med)
        #expect(run(repo).0 == .nothingToCopy)
        #expect(try repo.factorDay(on: now) == nil)
    }
}
