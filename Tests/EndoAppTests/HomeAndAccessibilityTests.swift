// Issues #44 (Home) and #43 (accessibility): the parts that are plain logic.
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import EndoApp

@Suite("Home greeting by time of day (#44)")
struct GreetingTests {
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    /// A fixed clock: 2026-06-15 at `hour`:`minute` in the test calendar.
    private static func clock(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: hour, minute: minute))!
    }

    @Test(arguments: [
        (0, Greeting.night), (4, .night), (5, .morning), (11, .morning), (12, .afternoon),
        (17, .afternoon), (18, .evening), (22, .evening), (23, .night),
    ])
    func greetingFollowsTheHour(hour: Int, expected: Greeting) {
        #expect(Greeting.at(Self.clock(hour), calendar: Self.calendar) == expected)
    }

    @Test func boundariesAreToTheMinute() {
        #expect(Greeting.at(Self.clock(11, 59), calendar: Self.calendar) == .morning)
        #expect(Greeting.at(Self.clock(12, 0), calendar: Self.calendar) == .afternoon)
        #expect(Greeting.at(Self.clock(4, 59), calendar: Self.calendar) == .night)
    }

    /// The hour is the hour where the user is, not UTC.
    @Test func greetingUsesTheGivenCalendar() {
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let nineInBerlin = Self.clock(9)          // 16:00 in Tokyo
        #expect(Greeting.at(nineInBerlin, calendar: Self.calendar) == .morning)
        #expect(Greeting.at(nineInBerlin, calendar: tokyo) == .afternoon)
    }

    @Test func everyGreetingHasItsOwnPlainText() {
        let texts = Greeting.allCases.map(\.text)
        #expect(Set(texts).count == Greeting.allCases.count)
        for text in texts {
            #expect(!text.isEmpty)
            for verb in ClaimsPolicy.forbiddenVerbs {
                #expect(!text.lowercased().contains(verb.lowercased()))
            }
        }
    }
}

// `SeverityControl` is a view, so its helpers are main-actor code; called from another thread they trap.
@MainActor
@Suite("Severity control for VoiceOver (#43)")
struct SeverityControlAccessibilityTests {
    @Test func oneStepPerSwipe() {
        #expect(SeverityControl.stepped(4, .increment) == 5)
        #expect(SeverityControl.stepped(4, .decrement) == 3)
    }

    @Test func staysWithinZeroToTen() {
        #expect(SeverityControl.stepped(10, .increment) == 10)
        #expect(SeverityControl.stepped(0, .decrement) == 0)
        // A value from a bad binding is brought back into range first.
        #expect(SeverityControl.stepped(42, .decrement) == 9)
        #expect(SeverityControl.stepped(-3, .increment) == 1)
    }

    @Test func spokenValueNamesTheNumberAndThePreset() {
        #expect(SeverityControl.spokenValue(4) == "4 of 10")
        #expect(SeverityControl.spokenValue(6) == "6 of 10, Moderate")
        #expect(SeverityControl.spokenValue(99) == "10 of 10")
    }
}

@Suite("Cues that do not depend on colour (#43)")
struct SelectionCueTests {
    @Test func outlineOnlyForASelectedControlWithTheSettingOn() {
        #expect(SelectionCue.needsOutline(isSelected: true, differentiateWithoutColor: true))
        #expect(!SelectionCue.needsOutline(isSelected: true, differentiateWithoutColor: false))
        #expect(!SelectionCue.needsOutline(isSelected: false, differentiateWithoutColor: true))
    }
}

@Suite("Bloom palette with Increase Contrast (#43)")
struct BloomContrastTests {
    private static func luminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func linear(_ v: CGFloat) -> Double {
            let v = Double(v)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// The WCAG contrast ratio of two colours resolved for `traits`.
    private static func ratio(_ a: UIColor, _ b: UIColor, _ traits: UITraitCollection) -> Double {
        let la = luminance(a.resolvedColor(with: traits)), lb = luminance(b.resolvedColor(with: traits))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func traits(_ style: UIUserInterfaceStyle, _ contrast: UIAccessibilityContrast) -> UITraitCollection {
        UITraitCollection { $0.userInterfaceStyle = style; $0.accessibilityContrast = contrast }
    }

    private static let surfaces: [UIColor] = [.bloomCanvas, .bloomSurface, .bloomSurfaceSunken, .bloomCard, .bloomPetal]

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func textTokensReachAAOnEverySurface(style: UIUserInterfaceStyle) {
        let high = Self.traits(style, .high)
        for text in [UIColor.bloomInk, .bloomInkSecondary, .bloomInkMuted, .bloomPlum] {
            for surface in Self.surfaces {
                #expect(Self.ratio(text, surface, high) >= 4.5)
            }
        }
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func strokesAndTintReachThreeToOne(style: UIUserInterfaceStyle) {
        let high = Self.traits(style, .high)
        for line in [UIColor.bloomStrokeSubtle, .bloomPetalLine, .bloomRose] {
            for surface in Self.surfaces {
                #expect(Self.ratio(line, surface, high) >= 3.0)
            }
        }
    }

    /// Without the setting the palette is the one that shipped: nothing changes for everybody else.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func normalContrastKeepsTheShippedColours(style: UIUserInterfaceStyle) {
        let normal = Self.traits(style, .normal), unspecified = Self.traits(style, .unspecified)
        for token in [UIColor.bloomInkSecondary, .bloomInkMuted, .bloomStrokeSubtle, .bloomPetalLine, .bloomRose] {
            #expect(token.resolvedColor(with: normal) == token.resolvedColor(with: unspecified))
            #expect(token.resolvedColor(with: normal) != token.resolvedColor(with: Self.traits(style, .high)))
        }
        let light = Self.traits(.light, .normal)
        #expect(UIColor.bloomInkMuted.resolvedColor(with: light)
            == UIColor(red: 169 / 255, green: 151 / 255, blue: 164 / 255, alpha: 1))
    }
}

@Suite("No fixed font sizes (#43)")
struct DynamicTypeTests {
    /// The only places that may call `.system(size:` and why.
    private static let allowed: [String: (count: Int, reason: String)] = [
        "DesignSystem/BloomTypography.swift":
            (1, "`BloomScaledFont`: the size comes from `@ScaledMetric`, so it scales."),
        "Features/Progress/LoggingProgressView.swift":
            (3, "`DayDot`: a day number and checkmark inside a circle of fixed diameter (a calendar "
                + "cell). They are sized from the circle so they cannot spill out of it; the day is also "
                + "spoken by VoiceOver from the cell's label."),
    ]

    @Test func fixedSizesAreOnlyWhereListed() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/EndoApp")
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var found: [String: Int] = [:]
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            // Count code lines only: a comment may name the API.
            let hits = text.split(separator: "\n").filter { line in
                let code = line.trimmingCharacters(in: .whitespaces)
                return !code.hasPrefix("//") && code.contains(".system(size:")
            }.count
            if hits > 0 { found[String(url.path.dropFirst(root.path.count + 1))] = hits }
        }
        #expect(found == Self.allowed.mapValues(\.count),
                "A fixed font size does not follow Dynamic Type. Use a text style or `.bloomFont(size:relativeTo:)`.")
    }
}

/// A hyphenated `Text` can ask for less height than it needs at the width it reports, and is then cut
/// off with "…" (German, largest text size). `wrapsFully()` has to give it all its lines.
@MainActor
@Suite("Wrapped text keeps its last line (#43)")
struct FullyWrappedTextTests {
    /// The size of `view` when `width` is offered. A fresh host each time: a used one answers from cache.
    private static func fit(_ view: some View, _ width: CGFloat, _ size: DynamicTypeSize) -> CGSize {
        let host = UIHostingController(rootView: view
            .environment(\.dynamicTypeSize, size)
            .environment(\.locale, Locale(identifier: "de_DE")))
        host.safeAreaRegions = []
        return host.sizeThatFits(in: CGSize(width: width, height: 100_000))
    }

    /// Every longer German text of the app, in the width of a Home card on an iPhone 17 Pro.
    @Test(arguments: [DynamicTypeSize.large, .accessibility2, .accessibility5])
    func everyGermanTextGetsTheHeightItIsDrawnWith(size: DynamicTypeSize) throws {
        let url = try L10nSourceRegistry.repoRoot()
            .appendingPathComponent("Sources/EndoApp/Resources/Localizable.xcstrings")
        let texts = try L10nSourceRegistry.catalogEntries(url).compactMap { $0.values[.de] }.filter { $0.count > 20 }
        #expect(texts.count > 200)
        for text in texts {
            // The language is said explicitly: the tests run in English, and hyphenation follows it.
            let plain = Text(verbatim: text).font(.subheadline)
                .typesettingLanguage(.explicit(Locale.Language(identifier: "de")))
            let given = Self.fit(plain.wrapsFully(), 326, size)
            let drawn = Self.fit(plain, given.width, size)
            #expect(drawn.height <= given.height + 1, "\(text.prefix(60))")
            #expect(given.width <= 326)
        }
    }

    /// Text without the problem is laid out exactly as before.
    @Test func leavesOtherTextAlone() {
        for text in ["Kurz", "A quick check-in keeps your patterns rich and personal."] {
            let plain = Text(verbatim: text).font(.subheadline)
            #expect(Self.fit(plain.wrapsFully(), 326, .large) == Self.fit(plain, 326, .large))
        }
    }
}
