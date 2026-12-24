// Issue #46: the Home Screen widget, as far as it is logic: what it may know, what it shows on which day,
// when it changes by itself, and that the extension in the project fits the app.
import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import EndoApp

private func calendar(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}
private let berlin = calendar("Europe/Berlin")

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, in cal: Calendar = berlin) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

@Suite("Widget: what is shown on which day (#46)")
struct WidgetDayTests {
    private let snapshot = WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 5)

    @Test func loggedOpenAndEnded() {
        #expect(snapshot.day(on: date(2026, 12, 24, 23, 59), calendar: berlin) == .init(isLogged: true, streak: 5))
        // Midnight: today is open, the run still stands.
        #expect(snapshot.day(on: date(2026, 12, 25, 0, 0), calendar: berlin) == .init(isLogged: false, streak: 5))
        #expect(snapshot.day(on: date(2026, 12, 25, 23, 59), calendar: berlin) == .init(isLogged: false, streak: 5))
        // A whole day has passed without an entry.
        #expect(snapshot.day(on: date(2026, 12, 26, 0, 0), calendar: berlin) == .init(isLogged: false, streak: 0))
        #expect(snapshot.day(on: date(2027, 3, 1), calendar: berlin) == .init(isLogged: false, streak: 0))
    }

    /// The widget and the app agree on every day after the last entry, also across both clock changes,
    /// a month end and a year end.
    @MainActor
    @Test(arguments: ["2026-03-27", "2026-10-24", "2026-12-30", "2028-02-27"])
    func agreesWithTheAppOnEveryDay(last: String) throws {
        let keys = try (0..<4).map { try #require(DayKey.key(last, addingDays: -$0)) }
        let lastDay = try #require(DayKey.date(for: last, calendar: berlin))
        let written = try #require(WidgetPublisher.snapshot(loggedDayKeys: keys, now: lastDay, calendar: berlin))
        for offset in 0...4 {
            let now = berlin.date(byAdding: .day, value: offset, to: lastDay)!.addingTimeInterval(3 * 3600)
            let app = LoggingProgress(
                dates: keys.compactMap { DayKey.date(for: $0, calendar: berlin) }, today: now, calendar: berlin)
            let widget = written.day(on: now, calendar: berlin)
            #expect(widget.isLogged == app.loggedToday, "\(last) + \(offset)")
            #expect(widget.streak == app.currentStreak, "\(last) + \(offset)")
        }
    }

    /// Flying west: the last logged day has not begun there yet. The app ignores it for now, so does the
    /// widget.
    @Test func lastLoggedDayStillAhead() {
        let honolulu = calendar("Pacific/Honolulu")
        let now = date(2026, 12, 24, 1)     // still 23 December in Honolulu
        #expect(snapshot.day(on: now, calendar: honolulu) == .init(isLogged: true, streak: 4))
        let single = WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 1)
        #expect(single.day(on: now, calendar: honolulu) == .init(isLogged: false, streak: 0))
    }

    @Test func aDamagedFileShowsAnOpenDay() {
        for bad in [WidgetSnapshot(lastLoggedDayKey: "", runLength: 5),
                    WidgetSnapshot(lastLoggedDayKey: "2026-02-31", runLength: 5),
                    WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 0),
                    WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: -3)] {
            #expect(bad.day(on: date(2026, 12, 24), calendar: berlin) == .init(isLogged: false, streak: 0))
        }
    }
}

@Suite("Widget: when it changes by itself (#46)")
struct WidgetScheduleTests {
    @Test func nowAndTheNextTwoMidnights() {
        #expect(WidgetSchedule.dates(from: date(2026, 12, 24, 18, 30), calendar: berlin)
            == [date(2026, 12, 24, 18, 30), date(2026, 12, 25, 0), date(2026, 12, 26, 0)])
    }

    /// Days of 23 and 25 hours, and a zone where the clock change skips midnight itself.
    @Test func midnightsAreRealMidnights() {
        #expect(WidgetSchedule.dates(from: date(2026, 3, 28, 12), calendar: berlin).dropFirst()
            == [date(2026, 3, 29, 0), date(2026, 3, 30, 0)])
        #expect(WidgetSchedule.dates(from: date(2026, 10, 24, 12), calendar: berlin).dropFirst()
            == [date(2026, 10, 25, 0), date(2026, 10, 26, 0)])
        let santiago = calendar("America/Santiago")
        for entry in WidgetSchedule.dates(from: date(2026, 9, 5, 12, in: santiago), calendar: santiago).dropFirst() {
            #expect(santiago.startOfDay(for: entry) == entry)
        }
    }

    /// The three entries cover everything the widget will ever show without the app running.
    @Test func entriesCoverTheWholeStory() {
        let snapshot = WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 3)
        let days = WidgetSchedule.dates(from: date(2026, 12, 24, 21), calendar: berlin)
            .map { snapshot.day(on: $0, calendar: berlin) }
        #expect(days == [.init(isLogged: true, streak: 3), .init(isLogged: false, streak: 3), .init(isLogged: false, streak: 0)])
    }
}

@MainActor
@Suite("Widget: what the app writes for it (#46)")
struct WidgetPublisherTests {
    private let consented = ConsentState.consented(Date(timeIntervalSince1970: 1_700_000_000))

    /// The state a publisher sees, and its file in a directory of its own.
    @MainActor
    private final class World {
        var consent: ConsentState
        var lockOn = false
        var days: [String]?
        var reloads = 0
        let store: WidgetSnapshotStore

        init(consent: ConsentState, days: [String]?) throws {
            self.consent = consent
            self.days = days
            let directory = FileManager.default.temporaryDirectory.appending(path: "widget-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            store = WidgetSnapshotStore(directory: directory)
        }

        lazy var publisher = WidgetPublisher(
            store: store, consent: { self.consent }, isLockOn: { self.lockOn },
            loggedDayKeys: { self.days }, reloadWidget: { self.reloads += 1 })

        var fileExists: Bool {
            FileManager.default.fileExists(atPath: store.directory!.appending(path: WidgetSnapshotStore.fileName).path)
        }
        func refresh() { publisher.refresh(now: date(2026, 12, 24), calendar: berlin) }
    }

    @Test func snapshotIsTheRunThatEndsOnTheLastLoggedDay() {
        func make(_ keys: [String]) -> WidgetSnapshot? {
            WidgetPublisher.snapshot(loggedDayKeys: keys, now: date(2026, 12, 24), calendar: berlin)
        }
        #expect(make([]) == nil)
        #expect(make(["2026-12-24", "2026-12-23", "2026-12-23", "2026-12-21"])
            == WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 2))
        #expect(make(["2026-12-10", "2026-12-09"]) == WidgetSnapshot(lastLoggedDayKey: "2026-12-10", runLength: 2))
        #expect(make(["2026-12-31", "2026-12-23"]) == WidgetSnapshot(lastLoggedDayKey: "2026-12-23", runLength: 1),
                "A day after today does not count, as in the app.")
        #expect(make(["garbage"]) == nil)
    }

    /// The file holds the two values and nothing else.
    @Test func theFileHoldsADayAndANumber() throws {
        let world = try World(consent: consented, days: ["2026-12-24"])
        world.refresh()
        let data = try Data(contentsOf: world.store.directory!.appending(path: WidgetSnapshotStore.fileName))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["lastLoggedDayKey", "runLength"])
        #expect(world.store.read() == WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 1))
        #expect(world.reloads == 1)
        world.refresh()
        #expect(world.reloads == 1, "Nothing changed: the widget is not drawn again.")
    }

    @Test func withdrawingConsentRemovesTheFile() throws {
        let world = try World(consent: consented, days: ["2026-12-24"])
        world.refresh()
        #expect(world.fileExists)
        world.consent = .notConsented
        world.refresh()
        #expect(!world.fileExists)
        #expect(world.reloads == 2, "The widget has to forget it too.")
    }

    @Test func theAppLockRemovesTheFile_andUnlockingTheSettingBringsItBack() throws {
        let world = try World(consent: consented, days: ["2026-12-24"])
        world.refresh()
        world.lockOn = true
        world.refresh()
        #expect(!world.fileExists)
        world.lockOn = false
        world.refresh()
        #expect(world.fileExists)
    }

    /// Without consent (or with the lock on) the log is not even read.
    @Test func doesNotReadTheLogWithoutConsent() throws {
        let world = try World(consent: .notConsented, days: nil)
        let publisher = WidgetPublisher(
            store: world.store, consent: { .notConsented }, isLockOn: { false },
            loggedDayKeys: { Issue.record("read before consent"); return [] }, reloadWidget: {})
        publisher.refresh()
        #expect(!world.fileExists)
    }

    @Test func anUnreadableStoreKeepsTheFile_aDamagedFileIsReplaced() throws {
        let world = try World(consent: consented, days: ["2026-12-24"])
        world.refresh()
        world.days = nil
        world.refresh()
        #expect(world.fileExists)

        try Data("not json".utf8).write(to: world.store.directory!.appending(path: WidgetSnapshotStore.fileName))
        world.days = []
        world.refresh()
        #expect(!world.fileExists)
    }

    /// An unsigned build has no App Group container: everything is a no-op.
    @Test func worksWithoutAnAppGroupContainer() {
        let store = WidgetSnapshotStore(directory: nil)
        store.write(WidgetSnapshot(lastLoggedDayKey: "2026-12-24", runLength: 1))
        #expect(store.read() == nil)
        store.write(nil)
    }

    /// The real wiring: a save, a deleted day and "Erase all data" reach the file by themselves.
    @Test func followsTheStore() async throws {
        let container = try makeModelContainer(inMemory: true)
        let world = try World(consent: consented, days: nil)
        let publisher = WidgetPublisher(
            store: world.store, consent: { world.consent }, isLockOn: { false },
            loggedDayKeys: {
                try? SwiftDataRepository(context: ModelContext(container)).allDayEntries().map(\.resolvedDayKey)
            },
            reloadWidget: {})
        publisher.follow(container)

        let repo = SwiftDataRepository(context: ModelContext(container))
        let today = DayKey.key(for: .now)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        try repo.checkInMarker(on: yesterday)
        try repo.checkInMarker(on: .now)
        await settle()
        #expect(world.store.read() == WidgetSnapshot(lastLoggedDayKey: today, runLength: 2))

        try repo.deleteDay(.now)
        await settle()
        #expect(world.store.read()?.runLength == 1)

        try repo.eraseAllData()
        await settle()
        #expect(!world.fileExists, "Erase all data clears the widget's file.")
    }

    private func settle() async { try? await Task.sleep(for: .milliseconds(100)) }
}

@Suite("Widget: link, copy and project settings (#46)")
struct WidgetTargetTests {
    @Test func onlyTheWidgetsOwnLinkOpensTheCheckIn() {
        #expect(WidgetLink.opensCheckIn(WidgetLink.checkIn))
        #expect(!WidgetLink.opensCheckIn(URL(string: "openendo://other")!))
        #expect(!WidgetLink.opensCheckIn(URL(string: "https://example.com/checkin")!))
    }

    /// Visible without unlocking: no health words, and the usual claims audit.
    @Test func copyIsNeutral() {
        let onTheWidget = [WidgetCopy.logToday, WidgetCopy.todayDone, WidgetCopy.streakLine(1), WidgetCopy.streakLine(9)]
        for text in onTheWidget {
            for word in ["pain", "symptom", "bleed", "period", "cycle", "endo", "medic", "health", "mood"] {
                #expect(!text.lowercased().contains(word), "\(text)")
            }
        }
        for text in WidgetCopy.auditableStrings {
            #expect(!text.isEmpty)
            for verb in ClaimsPolicy.forbiddenVerbs { #expect(!text.lowercased().contains(verb.lowercased()), "\(text)") }
        }
    }

    private static func plist(_ path: String) throws -> [String: Any] {
        let url = try L10nSourceRegistry.repoRoot().appendingPathComponent(path)
        return try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
    }

    /// The App Store rejects an upload whose extension has another version than the app.
    @Test func versionsEqualTheApps() throws {
        let app = try Self.plist("Sources/EndoApp/Resources/Info.plist")
        let widget = try Self.plist("Sources/EndoAppWidget/Info.plist")
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            #expect(app[key] as? String == widget[key] as? String, "\(key): raise it in both Info.plist files")
        }
    }

    /// The built extension is inside the app, and named so that iOS accepts it.
    @Test func theExtensionIsEmbedded() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let widget = try #require(Bundle(url: plugIns.appending(path: "EndoAppWidget.appex")))
        #expect(widget.bundleIdentifier == "app.openendo.ios.widget")
        #expect(widget.infoDictionary?["CFBundleVersion"] as? String == Bundle.main.infoDictionary?["CFBundleVersion"] as? String)
        #expect(widget.localizations.contains("de"))
    }

    @Test func appAndWidgetShareExactlyTheOneGroup() throws {
        let key = "com.apple.security.application-groups"
        let app = try Self.plist("Sources/EndoApp/Resources/EndoApp.entitlements")
        let widget = try Self.plist("Sources/EndoAppWidget/EndoAppWidget.entitlements")
        #expect(app[key] as? [String] == [WidgetSnapshotStore.appGroup])
        #expect(widget[key] as? [String] == [WidgetSnapshotStore.appGroup])
        #expect(widget.count == 1, "The widget needs no iCloud, no Health, nothing else.")
    }

    /// With an App Group entitlement SwiftData would move the default store into the group container
    /// (`groupContainer: .automatic`). The user's entries must stay in the app's own container.
    @Test func theStoreStaysInTheAppsOwnContainer() throws {
        let source = try String(contentsOf: try L10nSourceRegistry.repoRoot()
            .appendingPathComponent("Sources/EndoApp/Persistence/ModelContainer+Config.swift"), encoding: .utf8)
        #expect(source.contains("groupContainer: .none"))
        let configuration = ModelConfiguration(
            schema: Schema(versionedSchema: CurrentSchema.self), groupContainer: .none, cloudKitDatabase: .none)
        #expect(configuration.url.path.hasPrefix(URL.applicationSupportDirectory.path))
        let bootstrap = try String(contentsOf: try L10nSourceRegistry.repoRoot()
            .appendingPathComponent("Sources/EndoApp/App/StoreBootstrap.swift"), encoding: .utf8)
        #expect(bootstrap.contains("groupContainer: .none"), "Setting a broken store aside looks in the same place.")
    }

    /// The view draws at the size of a small widget, at every text size, in each state.
    @MainActor
    @Test(arguments: [DynamicTypeSize.large, .accessibility5])
    func viewDrawsInEveryState(size: DynamicTypeSize) {
        for day in [nil, WidgetSnapshot.Day(isLogged: true, streak: 12), .init(isLogged: false, streak: 3), .init(isLogged: false, streak: 0)] {
            let renderer = ImageRenderer(content: TodayWidgetView(day: day)
                .environment(\.dynamicTypeSize, size).frame(width: 126, height: 126))
            #expect(renderer.uiImage != nil)
        }
    }
}
