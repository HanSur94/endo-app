// Issue #50 — the `-uitest-*` launch arguments are a Debug-only seam: one parser reads them, and the
// App Store (Release) build never sees them.
import Testing
import Foundation
@testable import EndoApp

@Suite("Launch options: UI-test arguments are parsed in one Debug-only place")
struct LaunchOptionsTests {

    private static var appSources: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/EndoApp")
    }

    @Test func aNormalLaunchHasTheDefaults() {
        #expect(LaunchOptions.parse(["EndoApp"]) == LaunchOptions())
        #expect(LaunchOptions().uiTestReset == false)
        #expect(LaunchOptions().healthFixture == .none)
    }

    @Test func seedsAndFixturesAreRead() {
        let options = LaunchOptions.parse([
            "EndoApp", "-uitest-reset", "-uitest-seed-insights", "-uitest-seed-explore-suppressed",
            "-uitest-health-seed", "-uitest-select-day", "2026-03-10", "-uitest-scatter-axes", "a,b",
            "-uitest-store-health", "memoryOnly",
        ])
        #expect(options.uiTestReset)
        #expect(options.seedInsights && options.seedExploreSuppressed && !options.seedDemo)
        #expect(options.healthFixture == .seed)
        #expect(options.scrubDay == DayKey.date(for: "2026-03-10"))
        #expect(options.scatterAxes == ["a", "b"])
        #expect(options.storeHealthOverride == .memoryOnly)
        #expect(LaunchOptions.parse(["-uitest-reset", "-uitest-health-denied"]).healthFixture == .empty)
    }

    @Test func fixturesNeedTheResetArgumentAndBadValuesAreIgnored() {
        // Without `-uitest-reset` there is no in-memory store, so nothing may be paired with a real one.
        let alone = LaunchOptions.parse(["-uitest-health-seed", "-uitest-select-day", "2026-03-10"])
        #expect(alone.healthFixture == .none)
        #expect(alone.scrubDay == nil)
        let bad = LaunchOptions.parse(["-uitest-reset", "-uitest-select-day", "tomorrow", "-uitest-scatter-axes", "only-one", "-uitest-store-health"])
        #expect(bad.scrubDay == nil)
        #expect(bad.scatterAxes == nil)
        #expect(bad.storeHealthOverride == nil)
    }

    /// The arguments are read by `LaunchOptions.parse` only (compiled in DEBUG), and the seeds live in
    /// one file that is compiled in DEBUG only. A new `-uitest-` read anywhere else fails here.
    @Test func noOtherSourceFileReadsAUITestArgument() throws {
        let files = try #require(FileManager.default.enumerator(at: Self.appSources, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let name = url.lastPathComponent
            let text = try String(contentsOf: url, encoding: .utf8)
            if name == "LaunchOptions.swift" {
                // The parser sits inside `#if DEBUG`, and Release returns the defaults.
                let parser = try #require(text.range(of: "static func parse("))
                let guardStart = try #require(text.range(of: "#if DEBUG\n    /// Defensive parse"))
                #expect(guardStart.lowerBound < parser.lowerBound)
                #expect(text.contains("#else\n        return LaunchOptions()\n        #endif"))
                continue
            }
            if name == "UITestSeeds.swift" {
                let code = text.split(separator: "\n").drop { $0.hasPrefix("//") || $0.isEmpty }
                #expect(code.first == "#if DEBUG")
                #expect(text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("#endif"))
            }
            // Mentions in comments are fine; a string literal is a read.
            if text.contains("\"-uitest-") { offenders.append(name) }
        }
        #expect(offenders.isEmpty, "UI-test launch arguments read outside LaunchOptions: \(offenders)")
    }
}
