// EndoAppTests — the German string catalog and the German insight copy (quick 261212-deu).
//
// The claims and register scan of the catalog runs in `L10nAuditTests` through `L10nSourceRegistry`
// (the catalogs are registered COPY sources). This file adds what that scan cannot see:
//   • the catalog is COMPLETE: every key has German, nothing is new, stale or waiting for review;
//   • German keeps the format arguments of the English text;
//   • the glossary is followed (an English term with an approved German form uses that form);
//   • the few documented exceptions are PINNED, so a new one cannot slip in unnoticed;
//   • the insights package, which writes its own German, stays in step with the catalog and with
//     `l10n/claims-policy.de.json`.
import Foundation
import Testing
import EndoInsights
@testable import EndoApp

@Suite("German string catalog")
struct L10nCatalogTests {

    private static let catalogNames = ["Localizable", "InfoPlist"]

    private static func url(_ name: String) throws -> URL {
        try L10nSourceRegistry.repoRoot().appendingPathComponent("Sources/EndoApp/Resources/\(name).xcstrings")
    }

    private static func entries(_ name: String) throws -> [L10nSourceRegistry.CatalogEntry] {
        try L10nSourceRegistry.catalogEntries(try url(name))
    }

    /// English key → German value of the UI catalog.
    private static func german() throws -> [String: String] {
        var out: [String: String] = [:]
        for entry in try entries("Localizable") { out[entry.key] = entry.values[.de] }
        return out
    }

    /// The format specifiers of `text` as "position:type", sorted. `%@ of %lld` → ["1:@", "2:lld"].
    private static func specifiers(_ text: String) -> [String] {
        let pattern = #"%(?:(\d+)\$)?((?:\.\d+)?(?:lld|ld|d|@|f|lf|llu|lu|u))"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let source = text as NSString
        var next = 1
        return regex.matches(in: text, range: NSRange(location: 0, length: source.length)).map { match in
            let explicit = match.range(at: 1).location == NSNotFound ? nil : Int(source.substring(with: match.range(at: 1)))
            let position = explicit ?? next
            next += 1
            return "\(position):\(source.substring(with: match.range(at: 2)))"
        }.sorted()
    }

    // MARK: Completeness

    @Test func everyKey_hasGerman_andNothingIsPending() throws {
        var translated = 0
        for name in Self.catalogNames {
            let data = try Data(contentsOf: try Self.url(name))
            let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(object["sourceLanguage"] as? String == "en")
            let strings = try #require(object["strings"] as? [String: [String: Any]])
            for (key, entry) in strings {
                // `stale` = the code no longer uses the key. Run scripts/l10n-sync.sh and remove it.
                #expect(entry["extractionState"] as? String != "stale", "\(name): stale key '\(key)'")
                if entry["shouldTranslate"] as? Bool == false { continue }
                let localizations = entry["localizations"] as? [String: [String: Any]] ?? [:]
                let unit = localizations["de"]?["stringUnit"] as? [String: Any]
                let value = unit?["value"] as? String ?? ""
                #expect(!value.isEmpty, "\(name): no German for '\(key)'")
                #expect(unit?["state"] as? String == "translated", "\(name): German for '\(key)' is not marked translated")
                translated += 1
            }
        }
        #expect(translated >= 400, "The catalogs must carry the whole UI (saw \(translated) German strings).")
    }

    @Test func untranslatedKeys_areOnlyTheOnesWithoutWords() throws {
        let skipped = try Self.entries("Localizable").filter { !$0.shouldTranslate }.map(\.key).sorted()
        #expect(skipped == ["", "%lld", "—"], "Only keys without words may be left untranslated: \(skipped)")
    }

    @Test func german_keepsTheFormatArguments() throws {
        for entry in try Self.entries("Localizable") {
            guard let de = entry.values[.de] else { continue }
            #expect(Self.specifiers(de) == Self.specifiers(entry.english),
                    "Format arguments differ for '\(entry.key)': \(entry.english) / \(de)")
        }
    }

    // MARK: Pinned exceptions

    /// Entries taken out of the claims scan. A disclaimer has to say what the app does NOT do, and it
    /// cannot say so without the words the scan forbids. The English `Disclaimer.text` has the same
    /// standing in the English audit.
    @Test func legalExemptions_arePinned() throws {
        let exempt = try Self.entries("Localizable").filter(\.isLegalExempt).map { String($0.english.prefix(40)) }.sorted()
        #expect(exempt == [
            "OpenEndo is an informational self-trackin",
            "Self-tracked, not diagnostic · OpenEndo",
        ].map { String($0.prefix(40)) }.sorted(), "Only the two disclaimers may be exempt: \(exempt)")
    }

    /// Glossary misses that are accepted, with the reason. Everything else must conform.
    private static let glossaryExceptions: [String: String] = [
        // "period" here is a span of time ("Zeitraum"), not menstruation ("Periode").
        "Mixed — both sources contributed to this period.": "period = Zeitraum",
        // The glossary approves the plural "Einblicke"; this is the label of a tile that counts one.
        "Insight": "singular of the approved form",
    ]

    @Test func german_followsTheGlossary() throws {
        let glossary = try L10nSourceRegistry.glossary(root: try L10nSourceRegistry.repoRoot())
        var misses: [String: String] = [:]
        var checked = 0
        for entry in try Self.entries("Localizable") where !entry.isLegalExempt {
            guard let de = entry.values[.de] else { continue }
            let verdict = glossary.conformance(en: L10nSourceRegistry.withoutFormatSpecifiers(entry.english),
                                               lang: .de,
                                               text: L10nSourceRegistry.withoutFormatSpecifiers(de))
            checked += 1
            if verdict != .pass { misses[entry.key] = "\(verdict) — \(de)" }
        }
        #expect(checked >= 400)
        let listed = misses.sorted { $0.key < $1.key }.map { "\($0.key) → \($0.value)" }.joined(separator: "\n")
        #expect(Set(misses.keys) == Set(Self.glossaryExceptions.keys),
                "Glossary misses must be exactly the documented ones:\n\(listed)")
    }

    // MARK: Controls (the checks above can fail)

    @Test func controls_seeABadCatalog() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("Localizable.xcstrings")
        let bad = """
        {"sourceLanguage":"en","version":"1.0","strings":{
          "Coffee":{"localizations":{"de":{"stringUnit":{"state":"translated","value":"Kaffee verursacht Schmerzen"}}}},
          "%lld days":{"localizations":{"de":{"stringUnit":{"state":"translated","value":"%@ Tage"}}}},
          "Skipped":{"comment":"l10n:legal-exempt: test","localizations":{"de":{"stringUnit":{"state":"translated","value":"heilt alles"}}}}
        }}
        """
        try Data(bad.utf8).write(to: file)
        let entries = try L10nSourceRegistry.catalogEntries(file)
        #expect(entries.count == 3)
        let coffee = try #require(entries.first { $0.key == "Coffee" })
        #expect(ClaimsPolicy.forLanguage(.de).violation(coffee.values[.de] ?? "") != nil)
        let days = try #require(entries.first { $0.key == "%lld days" })
        #expect(Self.specifiers(days.values[.de] ?? "") != Self.specifiers(days.english))
        #expect(entries.filter(\.isLegalExempt).map(\.key) == ["Skipped"])
        #expect(L10nSourceRegistry.withoutFormatSpecifiers("%1$@ von %2$lld, %.1f Std., 5%%") == "0 von 0, 0 Std., 5%")
    }
}

// MARK: - The insights package writes its own German

@Suite("German insight copy (package and app in step)")
struct GermanInsightCopyTests {

    private static func german() throws -> [String: String] {
        let url = try L10nSourceRegistry.repoRoot().appendingPathComponent("Sources/EndoApp/Resources/Localizable.xcstrings")
        var out: [String: String] = [:]
        for entry in try L10nSourceRegistry.catalogEntries(url) { out[entry.key] = entry.values[.de] }
        return out
    }

    /// The package cannot load `claims-policy.de.json`, so it carries a copy of the rules. Term by term.
    @Test func packageRules_mirrorTheGermanPolicyFile() {
        let policy = ClaimsPolicy.forLanguage(.de)
        #expect(GermanCopyDriftGuard.policyRevision == policy.policyRevision,
                "claims-policy.de.json changed: copy the rules into EndoInsights/GermanForbiddenTerms.swift")
        for category in RuleKinds.categoryOrder {
            let rules = policy.categories.ruleSet(category)
            for kind in RuleKinds.kindOrder {
                #expect(GermanCopyDriftGuard.terms[category]?[kind] == rules.terms(kind), "\(category)/\(kind) differs")
            }
        }
        #expect(GermanCopyDriftGuard.allowTokens == Set(policy.allow.tokens.map(\.token)))
        #expect(policy.allow.phrases.isEmpty, "The package mirror has no allow phrases; add them there first.")
    }

    /// Same verdict as the real matcher on the policy's own fixtures.
    @Test func packageGate_agreesWithThePolicyOnItsFixtures() {
        let policy = ClaimsPolicy.forLanguage(.de)
        #expect(policy.selfTest.mustFail.count >= 10)
        for fixture in policy.selfTest.mustFail {
            #expect(GermanCopyDriftGuard.violation(in: fixture.text) != nil, "package gate lets through: \(fixture.text)")
        }
        for text in policy.selfTest.mustPass {
            #expect(GermanCopyDriftGuard.violation(in: text) == nil, "package gate withholds: \(text)")
        }
    }

    /// Everything the package shows without the engine: fixed sentences, series names, units, labels.
    @Test func packageGerman_passesPolicyAndRegister() throws {
        let strings: [String] = InsightLanguage.$override.withValue(.de) {
            var out = [
                FlareDriftGuard.packageHeadline, FlareDriftGuard.packageDetail, FlareDriftGuard.packageContributing,
                FlareDriftGuard.packageSectionFlare, FlareDriftGuard.packageInsufficientTitle,
                FlareDriftGuard.packageInsufficientSubtitle, RecommendationsDriftGuard.packageDetail,
                RecommendationsDriftGuard.packageBeneficialHeadline(factor: "Yoga / Dehnen"),
                RecommendationsDriftGuard.packageAggravatingHeadline(symptom: "Kopfschmerzen", factor: "Koffein"),
            ]
            for series in ExploreSeriesCatalog.all {
                out.append(series.displayName)
                out.append(series.unit)
            }
            return out
        }
        #expect(strings.count >= 100)
        #expect(strings.contains("Schlaf") && strings.contains("von 10"), "The package did not answer in German.")
        let audited = strings.filter { !$0.isEmpty }.map { L10nString(lang: .de, text: $0, origin: "EndoInsights") }
        let findings = try L10nSourceRegistry.auditFindings(audited)
        #expect(findings.isEmpty, "\(findings.joined(separator: "\n"))")
    }

    /// The cards show the package's sentences; the app keeps the same sentences for its audit. Both in German.
    @Test func catalogGerman_equalsPackageGerman_forTheSharedSentences() throws {
        let de = try Self.german()
        try InsightLanguage.$override.withValue(.de) {
            #expect(de[FlareCopy.sectionFlare] == FlareDriftGuard.packageSectionFlare)
            #expect(de[FlareCopy.headline] == FlareDriftGuard.packageHeadline)
            #expect(de[FlareCopy.detail] == FlareDriftGuard.packageDetail)
            #expect(de[FlareCopy.contributing] == FlareDriftGuard.packageContributing)
            #expect(de[FlareCopy.insufficientTitle] == FlareDriftGuard.packageInsufficientTitle)
            #expect(de[FlareCopy.insufficientSubtitle] == FlareDriftGuard.packageInsufficientSubtitle)
            #expect(de[RecommendationsCopy.detail] == RecommendationsDriftGuard.packageDetail)

            let beneficial = try #require(de["You tend to feel better on days with %@ — a pattern in your own data."])
            #expect(String(format: beneficial, "Yoga / Dehnen")
                == RecommendationsDriftGuard.packageBeneficialHeadline(factor: "Yoga / Dehnen"))
            let aggravating = try #require(
                de["Your %@ tends to be more intense on days with %@ — something you might explore."])
            #expect(String(format: aggravating, "Kopfschmerzen", "Koffein")
                == RecommendationsDriftGuard.packageAggravatingHeadline(symptom: "Kopfschmerzen", factor: "Koffein"))
        }
    }

    /// A symptom or body area has one German name, whether the app or the package prints it.
    @Test func labels_areTheSameInAppAndPackage() throws {
        let de = try Self.german()
        InsightLanguage.$override.withValue(.de) {
            for type in EndoApp.SymptomType.allCases {
                let package = EndoInsights.SymptomType(rawValue: type.rawValue)?.displayName
                #expect(de[type.plainLabel] == package, "\(type.rawValue): \(de[type.plainLabel] ?? "-") / \(package ?? "-")")
            }
            for region in EndoApp.BodyRegion.allCases {
                let package = EndoInsights.BodyRegion(rawValue: region.rawValue)?.displayName
                #expect(de[region.plainLabel] == package, "\(region.rawValue): \(de[region.plainLabel] ?? "-") / \(package ?? "-")")
            }
        }
    }

    @Test func fingerprint_changesWithTheLanguage_andEnglishIsUnchanged() {
        let english = InsightFingerprint.make(snapshots: [], dismissed: ["a"], language: .en)
        let german = InsightFingerprint.make(snapshots: [], dismissed: ["a"], language: .de)
        #expect(english != german)
        #expect(german == english + "|de")
        #expect(english == InsightFingerprint.make(snapshots: [], dismissed: ["a"]))
    }
}
