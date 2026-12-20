// Issue #47: where feedback goes, what an e-mail contains, and when a rating is asked for.
import Foundation
import Testing
@testable import EndoApp

@Suite("Feedback channel (#47)")
struct FeedbackChannelTests {

    /// THE RULE: while the contact address is the 1.1.0 placeholder (a personal mailbox), the app offers
    /// no e-mail feedback and points to the public issue page.
    @Test func placeholderAddressFallsBackToTheIssuePage() {
        #expect(!FeedbackChannel.isProjectMailbox(PrivacyPolicyText.contactEmail)
            || FeedbackChannel.current == .mail(address: PrivacyPolicyText.contactEmail))
        // Today the constant IS the placeholder. When the owner sets the project mailbox, this
        // expectation is the one to turn round (and `PrivacyPolicyTests` pins the new address).
        #expect(FeedbackChannel.current == .issuesPage(ProjectLinks.issues))
    }

    /// One source of truth: the channel is derived from `PrivacyPolicyText.contactEmail` and nothing else.
    @Test func channelFollowsTheOneConstant() {
        #expect(FeedbackChannel.current == FeedbackChannel.resolve(contactEmail: PrivacyPolicyText.contactEmail))
    }

    /// Any real address switches e-mail on, whatever its domain. (`example.org` is reserved for examples.)
    @Test(arguments: ["hello@example.org", "Feedback@Example.org", "project.mailbox@mail.example.org"])
    func aProjectMailboxSwitchesMailOn(address: String) {
        #expect(FeedbackChannel.resolve(contactEmail: address) == .mail(address: address))
    }

    @Test(arguments: ["", "   ", "not-an-address", "@example.org", "someone@", "someone@localhost", "a b@example.org",
                      "someone@.org", "someone@example."])
    func somethingThatIsNoAddressFallsBackToo(address: String) {
        #expect(FeedbackChannel.resolve(contactEmail: address) == .issuesPage(ProjectLinks.issues))
    }

    @Test func thePlaceholderIsRecognisedHoweverItIsWritten() {
        // Built from the constant, so the personal address is not spelled out a second time here.
        let placeholder = PrivacyPolicyText.contactEmail
        guard !FeedbackChannel.isProjectMailbox(placeholder) else { return }   // the owner has set a real one
        #expect(!FeedbackChannel.isProjectMailbox(placeholder.uppercased()))
        #expect(!FeedbackChannel.isProjectMailbox("  \(placeholder)\n"))
    }

    @Test func issuePageIsTheProjectsOwnAndHTTPS() {
        #expect(ProjectLinks.issues.scheme == "https")
        #expect(ProjectLinks.issues.host == "github.com")
        #expect(ProjectLinks.issues.path == "/HanSur94/endo-app/issues")
    }
}

@Suite("Feedback e-mail (#47)")
struct FeedbackMessageTests {
    private let diagnostics = FeedbackDiagnostics(appVersion: "1.2.0", build: "110", systemVersion: "26.5")

    @Test func byDefaultSwitchOff_theBodyIsEmpty() {
        let message = FeedbackMessage(to: "hello@example.org", diagnostics: nil)
        #expect(message.body.isEmpty)
        #expect(message.subject == FeedbackCopy.mailSubject)
        #expect(message.to == "hello@example.org")
    }

    @Test func withTheSwitchOn_onlyTheTwoVersionLinesAreAdded() {
        let message = FeedbackMessage(to: "hello@example.org", diagnostics: diagnostics)
        #expect(message.body == "\n\nOpenEndo 1.2.0 (110)\niOS 26.5")
        #expect(message.body.split(separator: "\n").count == 2)
    }

    /// What the device reports contains versions only: no device name, no model, no identifier.
    @Test func currentDiagnosticsAreVersionsOnly() {
        let text = FeedbackDiagnostics.current.text
        let lines = text.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].hasPrefix("OpenEndo "))
        #expect(lines[1].hasPrefix("iOS "))
        #expect(!text.contains("iPhone") && !text.contains("iPad") && !text.contains("Simulator"))
    }

    @Test func mailtoLinkCarriesTheSameMessage() throws {
        let url = try #require(FeedbackMessage(to: "hello@example.org", diagnostics: diagnostics).mailtoURL)
        #expect(url.scheme == "mailto")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == "hello@example.org")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["subject"] == FeedbackCopy.mailSubject)
        #expect(items["body"] == "\n\nOpenEndo 1.2.0 (110)\niOS 26.5")
        #expect(!url.absoluteString.contains(" "))

        let bare = try #require(FeedbackMessage(to: "hello@example.org", diagnostics: nil).mailtoURL)
        #expect(URLComponents(url: bare, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) == ["subject"])
    }

    @Test func copyIsPlain() {
        for text in FeedbackCopy.auditableStrings {
            #expect(!text.isEmpty)
            for verb in ClaimsPolicy.forbiddenVerbs { #expect(!text.lowercased().contains(verb.lowercased()), "\(text)") }
        }
    }
}

@Suite("Rating prompt (#47)")
struct ReviewPromptPolicyTests {
    private func moment(checkedIn: Bool = true, streak: Int = 7, worst: Int? = 3) -> ReviewPromptPolicy.Moment {
        .init(justCheckedIn: checkedIn, currentStreak: streak, worstSeverityToday: worst)
    }

    @Test func asksAfterACheckInThatCompletesAWeek() {
        #expect(ReviewPromptPolicy.shouldAsk(moment(), appVersion: "1.2.0", lastAskedVersion: nil))
        #expect(ReviewPromptPolicy.shouldAsk(moment(streak: 30, worst: nil), appVersion: "1.2.0", lastAskedVersion: nil))
    }

    @Test func notWithoutACheckIn_notBeforeAWeek() {
        #expect(!ReviewPromptPolicy.shouldAsk(moment(checkedIn: false), appVersion: "1.2.0", lastAskedVersion: nil))
        #expect(!ReviewPromptPolicy.shouldAsk(moment(streak: 6), appVersion: "1.2.0", lastAskedVersion: nil))
        #expect(!ReviewPromptPolicy.shouldAsk(moment(streak: 0), appVersion: "1.2.0", lastAskedVersion: nil))
    }

    /// Nobody is asked for stars on a day they logged strong pain.
    @Test func notOnAHardDay() {
        #expect(!ReviewPromptPolicy.shouldAsk(moment(worst: 7), appVersion: "1.2.0", lastAskedVersion: nil))
        #expect(!ReviewPromptPolicy.shouldAsk(moment(worst: 10), appVersion: "1.2.0", lastAskedVersion: nil))
        #expect(ReviewPromptPolicy.shouldAsk(moment(worst: 6), appVersion: "1.2.0", lastAskedVersion: nil))
    }

    @Test func atMostOncePerVersion() {
        #expect(!ReviewPromptPolicy.shouldAsk(moment(), appVersion: "1.2.0", lastAskedVersion: "1.2.0"))
        #expect(ReviewPromptPolicy.shouldAsk(moment(), appVersion: "1.3.0", lastAskedVersion: "1.2.0"))
        #expect(!ReviewPromptPolicy.shouldAsk(moment(), appVersion: "", lastAskedVersion: nil))
    }

    @Test func askingIsRememberedSoTheSameVersionNeverAsksTwice() {
        let name = "review-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(!ReviewPromptPolicy.askIfDue(moment(streak: 2), appVersion: "1.2.0", defaults: defaults))
        #expect(defaults.string(forKey: ReviewPromptPolicy.lastAskedVersionKey) == nil, "Not asked: nothing stored.")

        #expect(ReviewPromptPolicy.askIfDue(moment(), appVersion: "1.2.0", defaults: defaults))
        #expect(!ReviewPromptPolicy.askIfDue(moment(), appVersion: "1.2.0", defaults: defaults))
        #expect(!ReviewPromptPolicy.askIfDue(moment(streak: 60), appVersion: "1.2.0", defaults: defaults))
        // The next version may ask once more.
        #expect(ReviewPromptPolicy.askIfDue(moment(), appVersion: "1.2.1", defaults: defaults))
        #expect(!ReviewPromptPolicy.askIfDue(moment(), appVersion: "1.2.1", defaults: defaults))
    }
}
