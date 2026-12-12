// Quick 261212-deu — the language the app's own copy resolves in, and the two case helpers that keep
// label reuse correct in German.
//
// The app follows the system: iOS picks the best match between the user's preferred languages (or the
// per-app language in the Settings app) and the localizations in the bundle. `Localizable.xcstrings`
// carries English (the source language, whose text is the key) and German. Nothing here stores a
// choice or switches the language at runtime.
//
// WHY THE CASE HELPERS: English copy reuses one label in several positions by changing its case
// ("Pelvic pain" → "your pelvic pain tends to…", "bleeding" → "Bleeding"). German nouns keep their
// capital everywhere, so a blanket `lowercased()` or `capitalized` on a translated label is wrong.
// Every such reuse goes through `midSentence` / `asTitle`.
import Foundation
import EndoInsights

enum AppLanguage {
    /// The localization iOS chose for this launch, as a language code ("en" or "de").
    static var code: String {
        let chosen = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: chosen).language.languageCode?.identifier ?? "en"
    }

    static var isGerman: Bool { code == "de" }

    /// The same choice for the insights package, which renders its sentences itself.
    static var insights: InsightLanguage { isGerman ? .de : .en }

    /// A label placed in the middle of a sentence. English lowercases it; German returns it unchanged.
    static func midSentence(_ label: String) -> String {
        isGerman ? label : label.lowercased()
    }

    /// A label used as a heading. English title-cases every word (the 1.0 behaviour); German only makes
    /// sure the first letter is a capital.
    static func asTitle(_ label: String) -> String {
        guard isGerman else { return label.capitalized }
        guard let first = label.first else { return label }
        return first.uppercased() + label.dropFirst()
    }
}
