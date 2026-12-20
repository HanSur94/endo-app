// EndoInsights — shared golden vectors (GitHub issue #54): the Swift side.
//
// Reads `EndoInsights/GoldenVectors/<name>.input.json`, runs the public engine in English with the
// fixed UTC calendar, and compares the result with `<name>.expected.json`. The Kotlin suite
// (`android/insights/.../GoldenVectorTests.kt`) reads the SAME files, so the two engines are held to
// one behaviour. To regenerate after an intended behaviour change:
//     cd EndoInsights && ENDO_WRITE_GOLDEN=1 swift test --filter Golden
// then review the diff of the JSON files and run the Kotlin suite.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#54 shared golden vectors (Golden)")
struct GoldenVectorTests {

    static func run(_ scenario: GoldenScenario) -> [Insight] {
        InsightLanguage.$override.withValue(.en) {
            GoldenRunner.insights(for: scenario)
        }
    }

    /// The scenario names, from the files on disk (so a file without a generator entry is still checked).
    static var storedNames: [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: GoldenFiles.directory.path)) ?? []
        return files.filter { $0.hasSuffix(".input.json") }.map { String($0.dropLast(".input.json".count)) }.sorted()
    }

    @Test func writeVectorsWhenAsked() throws {
        guard GoldenFiles.writeMode else { return }
        for scenario in GoldenScenarios.all {
            try GoldenFiles.write(GoldenCodec.encode(scenario), to: GoldenFiles.input(scenario.name))
            // Expected output is computed from the file as it will be read back, not from memory.
            let stored = GoldenCodec.decodeScenario(try GoldenFiles.read(GoldenFiles.input(scenario.name)))
            try GoldenFiles.write(
                GoldenCodec.encodeExpected(scenario: stored, insights: Self.run(stored)),
                to: GoldenFiles.expected(scenario.name))
        }
    }

    @Test func everyGeneratorScenarioIsStored() {
        guard !GoldenFiles.writeMode else { return }
        #expect(Self.storedNames == GoldenScenarios.all.map(\.name).sorted())
        #expect(!Self.storedNames.isEmpty)
    }

    @Test func inputsMatchTheGenerator() throws {
        guard !GoldenFiles.writeMode else { return }
        for scenario in GoldenScenarios.all {
            let stored = try GoldenFiles.read(GoldenFiles.input(scenario.name)) as! NSDictionary
            let generated = GoldenCodec.encode(scenario) as NSDictionary
            #expect(stored == generated, "input of '\(scenario.name)' differs from the generator")
        }
    }

    @Test func engineOutputMatchesTheStoredVectors() throws {
        guard !GoldenFiles.writeMode else { return }
        for name in Self.storedNames {
            let scenario = GoldenCodec.decodeScenario(try GoldenFiles.read(GoldenFiles.input(name)))
            let expected = (try GoldenFiles.read(GoldenFiles.expected(name)) as! [String: Any])["insights"] as! [[String: Any]]
            let actual = Self.run(scenario).map(GoldenCodec.encode)
            #expect(actual.count == expected.count, "\(name): \(actual.count) insights, expected \(expected.count)")
            for (index, pair) in zip(actual, expected).enumerated() {
                #expect(pair.0 as NSDictionary == pair.1 as NSDictionary,
                        "\(name) insight \(index) (\(pair.1["signalKey"] ?? "?")) differs: \(pair.0)")
            }
        }
    }

    /// The Kotlin engine writes one decimal with `BigDecimal(...).setScale(1, HALF_EVEN)`; this pins what
    /// Swift writes for the same exact ties (the Kotlin test `oneDecimalFormat_matchesSwiftOnExactTies`).
    @Test func oneDecimalFormat_onExactTies() {
        InsightLanguage.$override.withValue(.en) {
            #expect(TrendsEngine.format(5.25) == "5.2")
            #expect(TrendsEngine.format(5.75) == "5.8")
            #expect(TrendsEngine.format(0.25) == "0.2")
            #expect(TrendsEngine.format(0.125) == "0.1")
            #expect(TrendsEngine.format(4.0) == "4.0")
            #expect(TrendsEngine.format(5.3) == "5.3")
            #expect(TrendsEngine.format(0.35) == "0.3")
            #expect(TrendsEngine.format(9.96) == "10.0")
        }
    }

    /// The codec itself: a snapshot survives the round trip through JSON unchanged.
    @Test func snapshotCodecRoundTrips() throws {
        for scenario in GoldenScenarios.all {
            let data = try JSONSerialization.data(withJSONObject: GoldenCodec.encode(scenario))
            let back = GoldenCodec.decodeScenario(try JSONSerialization.jsonObject(with: data))
            #expect(back.days == scenario.days)
            #expect(back.today == scenario.today)
            #expect(back.medicationNames == scenario.medicationNames)
        }
    }
}

/// How a scenario is run. One place, so the write path and the check path cannot differ.
enum GoldenRunner {
    static func insights(for scenario: GoldenScenario) -> [Insight] {
        let context = InsightsContext(
            suppression: scenario.suppression.map { $0.map { SuppressionPeriod(start: $0.start, end: $0.end) } },
            medicationNames: scenario.medicationNames)
        return InsightsEngine.insights(
            from: scenario.days, asOf: scenario.today,
            dismissed: Set(scenario.dismissed), context: context, calendar: GoldenCodec.calendar)
    }
}
