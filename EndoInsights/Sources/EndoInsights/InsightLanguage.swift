// EndoInsights — the language the package writes its own copy in (quick 261212-deu).
//
// Foundation only. The package builds its insight sentences and its series/label names itself, so it
// has to know the language. English is the source language and the default; German is the second.
//
// HOW THE LANGUAGE IS CHOSEN
//   • The host app sets `InsightLanguage.appDefault` once at launch, before it asks for any insight.
//   • `InsightLanguage.$override.withValue(.de) { … }` scopes a language to one task. Tests use it, so
//     a German test never changes what a parallel English test sees.
//   • `InsightLanguage.current` is what every copy site reads: the override if there is one, else the
//     app default.
//
// WHAT DOES NOT DEPEND ON THE LANGUAGE: which insights exist, their ids, signal keys, confidence,
// sample sizes and points. Only `headline`, `detail` and display names change. The numbers are the
// same; German writes a decimal comma.
import Foundation

public enum InsightLanguage: String, Sendable, CaseIterable {
    case en
    case de

    /// Task-scoped language, for tests and previews. `nil` means "use the app default".
    @TaskLocal public static var override: InsightLanguage?

    /// The process-wide language. The host app sets it once at launch.
    public static var appDefault: InsightLanguage {
        get { defaultBox.value }
        set { defaultBox.value = newValue }
    }

    /// The language copy is written in right now.
    public static var current: InsightLanguage { override ?? appDefault }

    private static let defaultBox = LanguageBox()
}

/// A lock-protected holder for the app default (the package has no actor to hang it on).
private final class LanguageBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: InsightLanguage = .en

    var value: InsightLanguage {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

/// Pick the English or the German wording for the current language. Both sides are autoclosures, so
/// only the one that is shown is built.
func loc(_ en: @autoclosure () -> String, de: @autoclosure () -> String) -> String {
    InsightLanguage.current == .de ? de() : en()
}

/// A number with one decimal: "5.3" in English, "5,3" in German.
func locDecimal(_ value: Double) -> String {
    let text = String(format: "%.1f", value)
    return InsightLanguage.current == .de ? text.replacingOccurrences(of: ".", with: ",") : text
}

/// „label“ — German sentences name a logged factor as a quoted entry name, so the label stays in its
/// base form whatever case the sentence would otherwise need.
func quoted(_ label: String) -> String {
    "\u{201E}\(label)\u{201C}"
}
