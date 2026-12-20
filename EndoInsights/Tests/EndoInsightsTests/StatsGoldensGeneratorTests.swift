// EndoInsights — the generator of `android/insights/src/test/resources/stats-goldens.json` (issue #54).
//
// The Kotlin engine has no `lgamma` / `erf` in its standard library and writes them by hand. That file
// pins them against the values Apple's libm returns. It used to come from a throwaway snippet that was
// never committed; this suite is that generator, kept in the repo:
//   • a normal `swift test` recomputes every value and fails when the committed file differs;
//   • `ENDO_WRITE_GOLDEN=1 swift test --filter Golden` rewrites the file.
import Testing
import Foundation
@testable import EndoInsights

@Suite("#54 stats goldens generator (Golden)")
struct StatsGoldensGeneratorTests {

    static let lgammaInputs: [Double] = [0.5, 1, 1.5, 2, 3, 4, 5, 6, 10, 11, 12, 13, 15, 21, 24, 25, 50, 100, 170, 171]
    static let erfInputs: [Double] = [-3, -2.5, -2, -1.5, -1, -(0.5.squareRoot()), -0.5, -0.25, 0, 0.25, 0.5, 0.5.squareRoot(), 1, 1.5, 2, 2.5, 3]
    static let normalCDFInputs: [Double] = [-3, -(7.0.squareRoot()), -2.5, -2, -1, -(0.5.squareRoot()), -0.5, 0, 0.5, 0.5.squareRoot(), 1, 2, 2.5, 7.0.squareRoot(), 3]

    static var file: URL {
        GoldenFiles.packageRoot.deletingLastPathComponent()
            .appendingPathComponent("android/insights/src/test/resources/stats-goldens.json")
    }

    static func lgammaValue(_ x: Double) -> Double { (lgamma as (Double) -> Double)(x) }

    static var tables: [(key: String, rows: [(x: Double, y: Double)])] {
        [
            ("lgamma", lgammaInputs.map { ($0, lgammaValue($0)) }),
            ("erf", erfInputs.map { ($0, erf($0)) }),
            ("normalCDF", normalCDFInputs.map { ($0, CorrelationStats.normalCDF($0)) }),
        ]
    }

    /// Shortest text that reads back as exactly the same Double; whole numbers without ".0".
    static func number(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int(value)) }
        return "\(value)"
    }

    static func render() -> String {
        var lines: [String] = ["{"]
        lines.append("  \"_generator\": \"EndoInsights/Tests/EndoInsightsTests/StatsGoldensGeneratorTests.swift (Foundation / libm)\",")
        lines.append("  \"_command\": \"cd EndoInsights && ENDO_WRITE_GOLDEN=1 swift test --filter Golden\",")
        lines.append("  \"_tolerance\": {")
        lines.append("    \"special_functions_relative\": 1e-9,")
        lines.append("    \"special_functions_absolute_floor\": 1e-12,")
        lines.append("    \"note\": \"Hand-rolled Lanczos(g=7) lgamma and high-precision erf are asserted against these libm goldens within relative 1e-9 (absolute 1e-12 near zero). Downstream p-value tests keep the Swift suite's own tolerances (Fisher 1e-3, Mann-Whitney/normalCDF 1e-6).\"")
        lines.append("  },")
        let all = tables
        for (index, table) in all.enumerated() {
            lines.append("  \"\(table.key)\": [")
            for (rowIndex, row) in table.rows.enumerated() {
                let comma = rowIndex == table.rows.count - 1 ? "" : ","
                lines.append("    {\"x\": \(number(row.x)), \"y\": \(number(row.y))}\(comma)")
            }
            lines.append(index == all.count - 1 ? "  ]" : "  ],")
        }
        lines.append("}")
        return lines.joined(separator: "\n") + "\n"
    }

    @Test func writeStatsGoldensWhenAsked() throws {
        guard GoldenFiles.writeMode else { return }
        try Self.render().write(to: Self.file, atomically: true, encoding: .utf8)
    }

    /// Every value in the committed file is what libm returns here (to the last few bits), for exactly
    /// these inputs.
    @Test func committedStatsGoldensMatchLibm() throws {
        guard !GoldenFiles.writeMode else { return }
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.file)) as! [String: Any]
        for table in Self.tables {
            let stored = (json[table.key] as! [[String: Any]]).map {
                (x: ($0["x"] as! NSNumber).doubleValue, y: ($0["y"] as! NSNumber).doubleValue)
            }
            #expect(stored.count == table.rows.count, "\(table.key): \(stored.count) rows, generator has \(table.rows.count)")
            for (row, expected) in zip(stored, table.rows) {
                #expect(row.x == expected.x, "\(table.key): input \(row.x) is not the generator's \(expected.x)")
                // libm may differ in the last bit between OS releases; the Kotlin gate is 1e-9 relative.
                let tolerance = max(1e-15, 4 * abs(expected.y) * Double.ulpOfOne)
                #expect(abs(row.y - expected.y) <= tolerance, "\(table.key)(\(row.x)): file has \(row.y), libm returns \(expected.y)")
            }
        }
    }
}
