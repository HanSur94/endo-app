// Requirement: CHCK-02 — fatigue-aware reminder DECISIONS are pure + unit-tested (D-19).
//
// GREEN (Plan 03-01 Task 3). isInQuietHours handles same-day AND midnight-crossing windows;
// shouldFireToday auto-suppresses a day already logged; MockNotificationScheduler records calls.
import Testing
import Foundation
import UserNotifications
@testable import EndoApp

@Suite("CHCK-02 notification fatigue logic")
struct NotificationSchedulerTests {

    private func dc(_ h: Int, _ m: Int = 0) -> DateComponents { DateComponents(hour: h, minute: m) }

    // D-19a same-day quiet window (13:00–14:00).
    @Test func quietHours_sameDayWindow() {
        let window = QuietHours(start: dc(13), end: dc(14))
        #expect(isInQuietHours(dc(13, 30), quietHours: window))   // inside
        #expect(isInQuietHours(dc(13), quietHours: window))       // inclusive lower
        #expect(isInQuietHours(dc(14), quietHours: window))       // inclusive upper
        #expect(!isInQuietHours(dc(12, 59), quietHours: window))  // just before
        #expect(!isInQuietHours(dc(15), quietHours: window))      // after
    }

    // D-19a MIDNIGHT-CROSSING quiet window (22:00–07:00) — the Open-Question-2 case.
    @Test func quietHours_midnightCrossingWindow() {
        let window = QuietHours(start: dc(22), end: dc(7))
        #expect(isInQuietHours(dc(23), quietHours: window))       // late evening (after lower)
        #expect(isInQuietHours(dc(2), quietHours: window))        // small hours (before upper)
        #expect(isInQuietHours(dc(22), quietHours: window))       // inclusive lower
        #expect(isInQuietHours(dc(7), quietHours: window))        // inclusive upper
        #expect(!isInQuietHours(dc(12), quietHours: window))      // midday — not quiet
        #expect(!isInQuietHours(dc(21, 59), quietHours: window))  // just before the window opens
        #expect(!isInQuietHours(dc(7, 1), quietHours: window))    // just after it closes
    }

    // No quiet hours configured ⇒ never quiet.
    @Test func quietHours_nilWindow_neverQuiet() {
        #expect(!isInQuietHours(dc(3), quietHours: nil))
    }

    // D-19b auto-suppress: a day already logged today ⇒ don't fire.
    @Test func shouldFireToday_loggedToday_isFalse() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let earlierSameDay = now.addingTimeInterval(-3600)
        #expect(!shouldFireToday(lastLoggedDay: earlierSameDay, now: now),
                "A day already logged must auto-suppress today's reminder (D-19b).")
    }

    // Not logged today (or ever) ⇒ fire.
    @Test func shouldFireToday_notLogged_isTrue() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let yesterday = now.addingTimeInterval(-86_400)
        #expect(shouldFireToday(lastLoggedDay: yesterday, now: now))
        #expect(shouldFireToday(lastLoggedDay: nil, now: now))
    }

    // The marker of the last logged day: today's reminder is not shown, tomorrow's is.
    @Test func suppressionStore_suppressesToday_butFiresTomorrow() {
        let defaults = UserDefaults(suiteName: "test.reminders.\(UUID().uuidString)")!
        let store = ReminderSuppressionStore(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        // Before any check-in: a reminder presents normally.
        #expect(store.shouldPresent(now: now), "With no logged day, today's reminder must present.")

        // After logging today (what cancelToday() records): today's banner is suppressed…
        store.lastLoggedDay = now
        #expect(!store.shouldPresent(now: now), "A day already logged must suppress today's reminder (D-19b).")

        // …but tomorrow's still presents.
        let tomorrow = now.addingTimeInterval(86_400)
        #expect(store.shouldPresent(now: tomorrow), "Tomorrow's reminder must still fire.")
    }

    // CR-01: the suppression marker round-trips through UserDefaults (it's a local date stamp, not a
    // health record) and clears back to nil.
    @Test func suppressionStore_marker_roundTripsAndClears() {
        let defaults = UserDefaults(suiteName: "test.reminders.\(UUID().uuidString)")!
        let store = ReminderSuppressionStore(defaults: defaults)
        #expect(store.lastLoggedDay == nil)

        let day = Date(timeIntervalSince1970: 1_700_000_000)
        store.lastLoggedDay = day
        #expect(store.lastLoggedDay.map { Int($0.timeIntervalSince1970) } == Int(day.timeIntervalSince1970))

        store.lastLoggedDay = nil
        #expect(store.lastLoggedDay == nil)
    }

    // MARK: - Issue #37: one request per reminder time and day

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// 2026-03-10 12:00 UTC.
    private var noon: Date { utc.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12))! }

    @Test func plan_coversTheComingDays_andSkipsTimesAlreadyPast() {
        let plan = plannedReminders(
            times: [dc(9), dc(20)], quietHours: nil, now: noon, lastLoggedDay: nil, calendar: utc)
        // Today 09:00 is over; today 20:00 and both times on the 13 following days remain.
        #expect(plan.count == 1 + 13 * 2)
        #expect(plan.first?.fireDate == DateComponents(year: 2026, month: 3, day: 10, hour: 20, minute: 0))
        #expect(plan.first?.identifier == "endo.reminder.20260310.1")
        #expect(plan.last?.fireDate == DateComponents(year: 2026, month: 3, day: 23, hour: 20, minute: 0))
        #expect(Set(plan.map(\.identifier)).count == plan.count, "Every request has its own identifier.")
    }

    @Test func plan_leavesTodayOut_onceTodayIsLogged_butKeepsTomorrow() {
        let plan = plannedReminders(
            times: [dc(20)], quietHours: nil, now: noon, lastLoggedDay: noon.addingTimeInterval(-3600), calendar: utc)
        #expect(!plan.contains { $0.identifier.hasPrefix(reminderIdentifierPrefix(for: noon, calendar: utc)) },
                "A day that is already logged gets no reminder — also when the app is closed.")
        #expect(plan.first?.fireDate == DateComponents(year: 2026, month: 3, day: 11, hour: 20, minute: 0))
        #expect(plan.count == 13)
    }

    @Test func plan_aLogFromYesterday_doesNotSilenceToday() {
        let plan = plannedReminders(
            times: [dc(20)], quietHours: nil, now: noon, lastLoggedDay: noon.addingTimeInterval(-86_400), calendar: utc)
        #expect(plan.first?.fireDate.day == 10)
        #expect(plan.count == 14)
    }

    @Test func plan_neverContainsATimeInsideQuietHours() {
        let quiet = QuietHours(start: dc(22), end: dc(7))
        let plan = plannedReminders(
            times: [dc(6, 30), dc(20), dc(23)], quietHours: quiet, now: noon, lastLoggedDay: nil, calendar: utc)
        #expect(plan.allSatisfy { $0.fireDate.hour == 20 })
        #expect(plannedReminders(times: [dc(23)], quietHours: quiet, now: noon, lastLoggedDay: nil, calendar: utc).isEmpty)
    }

    @Test func plan_staysBelowTheSystemLimit_earliestFirst() {
        let times = (8...20).map { dc($0) }   // 13 times a day × 14 days = 182 wanted
        let plan = plannedReminders(times: times, quietHours: nil, now: noon, lastLoggedDay: nil, calendar: utc)
        #expect(plan.count == reminderRequestLimit)
        #expect(reminderRequestLimit < 64, "iOS keeps at most 64 pending local notifications.")
        let fires = plan.compactMap { utc.date(from: $0.fireDate) }
        #expect(fires == fires.sorted(), "The cap keeps the earliest reminders.")
        #expect(fires.allSatisfy { $0 > noon })
    }

    @Test func dayPrefix_differsPerDay_soOneDayCanBeRemovedAlone() {
        let today = reminderIdentifierPrefix(for: noon, calendar: utc)
        let tomorrow = reminderIdentifierPrefix(for: noon.addingTimeInterval(86_400), calendar: utc)
        #expect(today == "endo.reminder.20260310.")
        #expect(tomorrow == "endo.reminder.20260311.")
        #expect(!"\(tomorrow)0".hasPrefix(today))
    }

    // MockNotificationScheduler records reschedule/cancel calls (no system calls).
    @MainActor
    @Test func mock_recordsCalls() async {
        let mock = MockNotificationScheduler()
        let times = [dc(20)]
        await mock.reschedule(times: times, quietHours: QuietHours(start: dc(22), end: dc(7)))
        await mock.cancelToday()
        await mock.cancelAll()
        _ = await mock.requestAuthorization()

        #expect(mock.rescheduleCalls.count == 1)
        #expect(mock.rescheduleCalls.first?.times == times)
        #expect(mock.cancelTodayCallCount == 1)
        #expect(mock.cancelAllCallCount == 1)
        #expect(mock.requestAuthorizationCallCount == 1)
    }
}
