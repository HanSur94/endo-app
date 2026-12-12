// Quick 261212-dar — claims/language audit for the copy this round added: affirmations, feelings,
// progress/streaks, companions. Same posture as `CopyAuditTests` (Pitfall 5): case-insensitive
// SUBSTRING scans against the `ClaimsPolicy` lists, so the copy has to be curated around host words
// too ("there" ⊃ "her", "because" ⊃ "use", "finished" ⊃ "she").
import Testing
import Foundation
@testable import EndoApp

@Suite("Wellbeing copy audit")
struct WellbeingCopyAuditTests {

    private func hits(_ text: String, in terms: [String]) -> [String] {
        let lower = text.lowercased()
        return terms.filter { lower.contains($0.lowercased()) }
    }

    /// Medical-purpose verbs + gendered tokens + alarmist terms: the lists every string must clear.
    private var baseline: [String] {
        ClaimsPolicy.forbiddenVerbs + ClaimsPolicy.forbiddenGenderedTokens + ClaimsPolicy.forbiddenAlarmist
    }

    // Affirmations clear ALL four lists — including the imperatives: a line is something a person says
    // to themself, never an instruction ("you should rest") and never a promise ("it will pass").
    @Test func affirmations_clearEveryPolicyList() {
        let lists = baseline + ClaimsPolicy.forbiddenImperatives
        for line in Affirmations.all {
            #expect(hits(line, in: lists).isEmpty, "Affirmation \"\(line)\" contains \(hits(line, in: lists)).")
        }
    }

    @Test func affirmations_areFirstPerson_distinct_andShort() {
        #expect(Affirmations.all.count >= 28, "At least four weeks without a repeat.")
        #expect(Set(Affirmations.all).count == Affirmations.all.count)
        for line in Affirmations.all {
            let words = Set(line.lowercased().split { !$0.isLetter }.map(String.init))
            #expect(!words.isDisjoint(with: ["i", "my", "me", "myself"]), "\"\(line)\" is not first-person.")
            #expect(!words.contains("you") && !words.contains("your"), "\"\(line)\" addresses the reader.")
            #expect(line.count <= 70, "\"\(line)\" is too long for the card.")
            #expect(line.hasSuffix("."))
        }
    }

    @Test func theDailyLine_isStableForTheDay_andMovesOn() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let morning = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 6))!
        let evening = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 22))!
        let tomorrow = cal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 6))!

        #expect(Affirmations.line(for: morning, calendar: cal) == Affirmations.line(for: evening, calendar: cal))
        #expect(Affirmations.line(for: morning, calendar: cal) != Affirmations.line(for: tomorrow, calendar: cal))
        #expect(Affirmations.line(for: morning, offset: 1, calendar: cal) == Affirmations.line(for: tomorrow, calendar: cal))
        // Total over any offset, including a full lap and a negative one.
        #expect(Affirmations.line(for: morning, offset: Affirmations.all.count, calendar: cal)
                == Affirmations.line(for: morning, calendar: cal))
        #expect(Affirmations.all.contains(Affirmations.line(for: morning, offset: -1_000_003, calendar: cal)))
        // A whole cycle of days shows every line once.
        let lap = (0..<Affirmations.all.count).map { Affirmations.line(for: morning, offset: $0, calendar: cal) }
        #expect(Set(lap).count == Affirmations.all.count)
    }

    @Test func feelingsCopy_clearsThePolicyLists() {
        for text in EmotionCopy.auditableStrings {
            #expect(hits(text, in: baseline).isEmpty, "Feelings copy \"\(text)\" contains \(hits(text, in: baseline)).")
        }
        #expect(hits(FactorKind.emotion.plainLabel, in: baseline).isEmpty)
    }

    // Progress copy also clears the imperatives: a run is a mirror, the app never tells anyone to log.
    @Test func progressAndCompanionCopy_clearThePolicyLists() {
        let lists = baseline + ClaimsPolicy.forbiddenImperatives
        for text in ProgressCopy.auditableStrings + AvatarCopy.auditableStrings + AffirmationCopy.auditableStrings {
            #expect(hits(text, in: lists).isEmpty, "Copy \"\(text)\" contains \(hits(text, in: lists)).")
        }
    }

    // Animal names are scanned for the verb + alarmist lists as substrings. The gendered tokens are
    // matched as WHOLE WORDS here, and only here: "Sheep" contains the letters "she", which is a
    // substring accident in an animal's name, not gendered copy.
    @Test func companionNames_areClean() {
        let substringLists = ClaimsPolicy.forbiddenVerbs + ClaimsPolicy.forbiddenAlarmist
        let gendered = Set(ClaimsPolicy.forbiddenGenderedTokens.map { $0.lowercased() })
        for avatar in Avatar.allCases {
            #expect(hits(avatar.name, in: substringLists).isEmpty)
            let words = Set(avatar.name.lowercased().split { !$0.isLetter }.map(String.init))
            #expect(words.isDisjoint(with: gendered), "Companion name \"\(avatar.name)\" is a gendered word.")
        }
    }

    @Test func newEnumLabels_clearThePolicyLists() {
        for type in ActivityType.allCases {
            #expect(hits(type.plainLabel, in: baseline).isEmpty, "\"\(type.plainLabel)\"")
        }
        for region in BodyRegion.allCases {
            #expect(hits(region.plainLabel, in: baseline).isEmpty, "\"\(region.plainLabel)\"")
        }
    }
}
