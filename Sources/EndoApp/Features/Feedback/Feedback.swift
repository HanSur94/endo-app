// In-app feedback (issue #47): where it goes, what is in it, and when the app asks for a rating.
// Everything here is plain logic; the screens are in `FeedbackView.swift`.
//
// THE ADDRESS has one source: `PrivacyPolicyText.contactEmail`. The value that shipped with 1.1.0 is a
// personal mailbox that the source marks as a placeholder until the project has its own. As long as
// that is the value, the app does NOT offer e-mail feedback (it would send users' mail about a health
// app to a private inbox) and points to the project's public issue page instead. Once the constant is
// set to the project mailbox, e-mail feedback switches on by itself: nothing else has to change.
import CryptoKit
import Foundation

enum ProjectLinks {
    /// The project's public issue tracker (needs a GitHub account; everything posted there is public).
    static let issues = URL(string: "https://github.com/HanSur94/endo-app/issues")!
}

/// Where feedback goes.
enum FeedbackChannel: Equatable {
    /// An e-mail to the project mailbox.
    case mail(address: String)
    /// No project mailbox yet: the public issue page.
    case issuesPage(URL)

    /// The channel in use.
    static var current: FeedbackChannel { resolve(contactEmail: PrivacyPolicyText.contactEmail) }

    static func resolve(contactEmail: String) -> FeedbackChannel {
        isProjectMailbox(contactEmail) ? .mail(address: contactEmail) : .issuesPage(ProjectLinks.issues)
    }

    /// SHA-256 of the placeholder address that shipped with 1.1.0 (lower-cased). The digest, not the
    /// address: a personal address is not repeated through the code.
    static let placeholderDigest = "7603472bfa09d5d8271e031950cb15130f52f973111a33a0c3e2e15a506cef63"

    /// A usable address that is not the 1.1.0 placeholder.
    static func isProjectMailbox(_ address: String) -> Bool {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !parts[1].hasPrefix("."),
              !parts[1].hasSuffix("."), !trimmed.contains(" ") else { return false }
        let digest = SHA256.hash(data: Data(trimmed.utf8)).map { String(format: "%02x", $0) }.joined()
        return digest != placeholderDigest
    }
}

/// The e-mail the feedback screen prepares. No attachment exists in this type on purpose: nothing from
/// the user's log, no file and no screenshot is ever added.
struct FeedbackMessage: Equatable {
    let to: String
    let subject: String
    let body: String

    /// - Parameter diagnostics: the two version lines, or `nil` when the user switched them off.
    init(to: String, diagnostics: FeedbackDiagnostics?) {
        self.to = to
        self.subject = FeedbackCopy.mailSubject
        // Two empty lines for the user's own text above the versions.
        self.body = diagnostics.map { "\n\n\($0.text)" } ?? ""
    }

    /// The same message as a `mailto:` link, for when the device has no mail account set up in Mail.
    var mailtoURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = to
        var items = [URLQueryItem(name: "subject", value: subject)]
        if !body.isEmpty { items.append(URLQueryItem(name: "body", value: body)) }
        components.queryItems = items
        // `URLComponents` leaves "+" as it is, and mail clients read that as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}

/// The only technical details feedback can carry, and only with the switch on: which version of the app
/// and which version of iOS. No device name, no identifier, nothing from the log.
struct FeedbackDiagnostics: Equatable {
    let appVersion: String
    let build: String
    let systemVersion: String

    var text: String {
        "OpenEndo \(appVersion) (\(build))\niOS \(systemVersion)"
    }

    static var current: FeedbackDiagnostics {
        let info = Bundle.main.infoDictionary
        return FeedbackDiagnostics(
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "?",
            build: info?["CFBundleVersion"] as? String ?? "?",
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString
                .replacingOccurrences(of: "Version ", with: ""))
    }
}

enum FeedbackCopy {
    static let sectionTitle = String(localized: "Feedback")
    static let row = String(localized: "Send feedback")
    static let screenTitle = String(localized: "Send feedback")
    static let mailIntro = String(localized: "Tell us what works, what does not and what is missing. Your message goes to the project by e-mail. Nothing from your log is attached.")
    static let diagnosticsToggle = String(localized: "Include app and iOS version")
    static let diagnosticsFooter = String(localized: "These two lines are added to the e-mail. You can read and change everything before you send it.")
    static let writeMail = String(localized: "Write e-mail")
    static let mailSubject = String(localized: "OpenEndo feedback")
    static let noMailApp = String(localized: "No e-mail app is set up on this device. You can write to this address from any e-mail account:")
    static let copyAddress = String(localized: "Copy address")
    static let issuesIntro = String(localized: "The project does not have its own mailbox yet. Until it does, feedback goes through the project's public page on GitHub.")
    static let issuesWarning = String(localized: "That page is public and needs a GitHub account. Please do not post anything about your health on it.")
    static let openIssues = String(localized: "Open the project page")
    static let rowFooter = String(localized: "Nothing from your log is sent with your feedback.")

    static var auditableStrings: [String] {
        [sectionTitle, row, screenTitle, mailIntro, diagnosticsToggle, diagnosticsFooter, writeMail, mailSubject,
         noMailApp, copyAddress, issuesIntro, issuesWarning, openIssues, rowFooter]
    }
}

// MARK: - Asking for a rating

/// When the app asks for an App Store rating (issue #47): after a clearly good moment, and at most once
/// per app version. iOS itself shows the prompt at most three times a year and not at all if the user
/// switched ratings off; this is the app's own, stricter rule on top.
enum ReviewPromptPolicy {
    static let lastAskedVersionKey = "review.lastAskedVersion"

    /// The run of logged days that counts as "this is working for me".
    static let streakNeeded = 7
    /// A day with a symptom at or above this is not the moment to ask for stars.
    static let hardDaySeverity = 7

    struct Moment: Equatable {
        /// The check-in for today was just saved.
        var justCheckedIn: Bool
        /// Consecutive logged days up to today.
        var currentStreak: Int
        /// The highest severity logged today (symptoms and pain areas), `nil` if none.
        var worstSeverityToday: Int?
    }

    /// Ask now?
    static func shouldAsk(_ moment: Moment, appVersion: String, lastAskedVersion: String?) -> Bool {
        guard !appVersion.isEmpty, lastAskedVersion != appVersion else { return false }
        guard moment.justCheckedIn, moment.currentStreak >= streakNeeded else { return false }
        if let worst = moment.worstSeverityToday, worst >= hardDaySeverity { return false }
        return true
    }

    /// `shouldAsk`, and if so remember the version so it is not asked again before the next update.
    static func askIfDue(_ moment: Moment, appVersion: String, defaults: UserDefaults = .standard) -> Bool {
        guard shouldAsk(moment, appVersion: appVersion,
                        lastAskedVersion: defaults.string(forKey: lastAskedVersionKey)) else { return false }
        defaults.set(appVersion, forKey: lastAskedVersionKey)
        return true
    }
}
