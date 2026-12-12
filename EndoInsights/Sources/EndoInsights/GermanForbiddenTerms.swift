// EndoInsights — the German half of the fail-closed copy gate (quick 261212-deu).
//
// Foundation only. `HonestyGate` withholds any insight whose copy makes a causal, imperative or alarmist
// claim. The English lists in `ForbiddenTerms` are substring lists; they cannot be used on German text
// ("Muster" contains "must", "Pause" contains "use"). German copy is therefore checked with the German
// rules instead.
//
// THE RULES ARE A MIRROR of `l10n/claims-policy.de.json` (policyRevision 1): same categories, same rule
// kinds, same terms, same allow tokens, same matching (`l10n/README.md` §Matching spec, steps 2-6). The
// package cannot load the app's resource, so the data is duplicated here. The app test
// `GermanInsightCopyTests` compares this mirror with the JSON term by term and verdict by verdict, so an
// edit to one side without the other fails a test.
import Foundation

enum GermanForbiddenTerms {

    /// One category's rules. `raw` matches anywhere in the folded text, `word` a whole token, `prefix`
    /// the start of a token, `stem` any part of a token, `phrase` consecutive tokens (last one by prefix).
    struct Rules: Sendable {
        let category: String
        let raw: [String]
        let word: [String]
        let prefix: [String]
        let stem: [String]
        let phrase: [String]
    }

    /// The policy revision this mirror was copied from.
    static let policyRevision = 1

    static let rules: [Rules] = [
        Rules(category: "diagnostic",
              raw: [],
              word: ["stadium", "stadien"],
              prefix: [],
              stem: ["diagnos", "erkenn", "erkannt", "feststell", "festgestell", "nachweis", "befund"],
              phrase: []),
        Rules(category: "treatment",
              raw: [],
              word: ["geheilt"],
              prefix: ["heil"],
              stem: ["behandl", "behandel", "therap", "linder", "vorbeug", "verhinder"],
              phrase: ["hilft gegen", "wirkt gegen"]),
        Rules(category: "causal",
              raw: [],
              word: ["wegen", "weil", "aufgrund", "infolge", "wirkt"],
              prefix: ["wirksam"],
              stem: ["verursach", "ursach", "ursäch", "auslös", "ausgelöst", "trigger", "verschlimmer", "verschlechter", "verbesser", "reduzier", "bewirk"],
              phrase: ["führt zu", "führen zu", "sorgt für"]),
        Rules(category: "certainty",
              raw: [],
              word: ["definitiv", "zweifellos", "gewiss"],
              prefix: [],
              stem: ["vorhersag", "vorhergesag", "vorherseh", "prognos", "voraussag", "garantier"],
              phrase: ["du wirst", "wirst du", "mit sicherheit"]),
        Rules(category: "alarmist",
              raw: [],
              word: ["akut", "droht", "drohend"],
              prefix: [],
              stem: ["gefahr", "gefähr", "notfall", "dringend", "alarm", "warn", "attacke", "anfall", "bedroh"],
              phrase: []),
        Rules(category: "imperative",
              raw: [],
              word: ["nimm", "iss", "trink", "geh", "beginne", "starte", "stoppe", "frag"],
              prefix: ["vermeid", "versuch", "sollt", "musst", "müss", "verzicht", "absetz"],
              stem: [],
              phrase: ["hör auf", "höre auf", "achte auf"]),
        Rules(category: "gendered",
              raw: [],
              word: ["mädchen", "dame", "damen"],
              prefix: [],
              stem: ["frau", "weiblich", "patientin"],
              phrase: []),
        Rules(category: "precision",
              raw: ["%", "p =", "p=", "r =", "r=", "p-wert", "p wert"],
              word: [],
              prefix: [],
              stem: [],
              phrase: []),
    ]

    /// Tokens that are fine although a rule would match them ("Behandlungsteam" contains "behandl").
    static let allowTokens: Set<String> = ["behandlungsteam", "behandlungsteams", "erkenntnis", "erkenntnisse", "erkenntnissen", "anerkannt", "anerkennen", "vorher", "pause"]

    /// The first forbidden term in `text`, or nil when it is clean. Categories and kinds are checked in
    /// the order of the policy file.
    static func violation(in text: String) -> String? {
        let folded = fold(text)
        let tokens = tokenize(text).filter { !allowTokens.contains($0) }
        for rule in rules {
            if let hit = rule.raw.first(where: { folded.contains($0) }) { return hit }
            if let hit = rule.word.first(where: { term in tokens.contains(term) }) { return hit }
            if let hit = rule.prefix.first(where: { term in tokens.contains { $0.hasPrefix(term) } }) { return hit }
            if let hit = rule.stem.first(where: { term in tokens.contains { $0.contains(term) } }) { return hit }
            if let hit = rule.phrase.first(where: { phraseMatches($0, in: text) }) { return hit }
        }
        return nil
    }

    /// A phrase needs its tokens next to each other, none of them an allow token. The last token is
    /// matched by prefix, so "führt zu" also catches "führt zum".
    private static func phraseMatches(_ phrase: String, in text: String) -> Bool {
        let tokens = tokenize(text)
        let term = tokenize(phrase)
        guard !term.isEmpty, term.count <= tokens.count else { return false }
        for start in 0...(tokens.count - term.count) {
            let window = Array(tokens[start..<(start + term.count)])
            if window.contains(where: { allowTokens.contains($0) }) { continue }
            let headEqual = zip(window.dropLast(), term.dropLast()).allSatisfy { $0 == $1 }
            if headEqual, window[window.count - 1].hasPrefix(term[term.count - 1]) { return true }
        }
        return false
    }

    /// Lowercase and fold "ß" to "ss" (the policy's one replace pair).
    static func fold(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "ß", with: "ss")
    }

    /// The folded tokens of `text`: maximal runs of letters and digits.
    static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            if isTokenScalar(scalar) {
                current.append(scalar)
            } else if !current.isEmpty {
                tokens.append(fold(String(current)))
                current = String.UnicodeScalarView()
            }
        }
        if !current.isEmpty { tokens.append(fold(String(current))) }
        return tokens
    }

    private static func isTokenScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber:
            return true
        default:
            return false
        }
    }
}

/// PUBLIC, TEST-SUPPORT-ONLY window onto the German mirror, for the app-side parity test (same precedent
/// as `RecommendationsDriftGuard`). Pure data and one pure function; nothing here widens the engine API.
public enum GermanCopyDriftGuard {

    /// The policy revision the package mirror was copied from.
    public static var policyRevision: Int { GermanForbiddenTerms.policyRevision }

    /// category → rule kind → terms, exactly as mirrored.
    public static var terms: [String: [String: [String]]] {
        var out: [String: [String: [String]]] = [:]
        for rule in GermanForbiddenTerms.rules {
            out[rule.category] = [
                "raw": rule.raw, "word": rule.word, "prefix": rule.prefix, "stem": rule.stem, "phrase": rule.phrase,
            ]
        }
        return out
    }

    /// The mirrored allow tokens.
    public static var allowTokens: Set<String> { GermanForbiddenTerms.allowTokens }

    /// The package gate's verdict on a German sentence: the first forbidden term, or nil.
    public static func violation(in text: String) -> String? { GermanForbiddenTerms.violation(in: text) }
}
