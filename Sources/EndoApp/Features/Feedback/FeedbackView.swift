// The feedback screen (issue #47), reached from Settings.
//
// With a project mailbox: a short explanation, ONE switch (add the app and iOS version, on by default,
// with the exact lines shown) and "Write e-mail", which opens the system mail composer, or a `mailto:`
// link when Mail has no account. The user sees and sends the e-mail themselves; nothing is attached and
// nothing is sent by the app.
//
// Without one (the address is still the 1.1.0 placeholder): the public issue page, with a plain warning
// that it is public.
import MessageUI
import SwiftUI
import UIKit

struct FeedbackView: View {
    var channel: FeedbackChannel = .current

    @AppStorage("feedback.includeDiagnostics") private var includeDiagnostics = true
    @State private var composing: FeedbackMessage?
    @State private var noMailApp = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            switch channel {
            case .mail(let address): mailSections(address)
            case .issuesPage(let url): issuesSections(url)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .tint(Color.plum)
        .navigationTitle(FeedbackCopy.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .readableFormWidth()
        .sheet(item: $composing) { message in
            MailComposeView(message: message)
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("feedback.screen")
    }

    @ViewBuilder
    private func mailSections(_ address: String) -> some View {
        Section {
            Text(FeedbackCopy.mailIntro)
                .fixedSize(horizontal: false, vertical: true)
        }
        Section {
            Toggle(FeedbackCopy.diagnosticsToggle, isOn: $includeDiagnostics)
                .accessibilityIdentifier("feedback.diagnosticsToggle")
            if includeDiagnostics {
                Text(FeedbackDiagnostics.current.text)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("feedback.diagnosticsPreview")
            }
        } footer: {
            Text(FeedbackCopy.diagnosticsFooter)
        }
        Section {
            Button {
                write(to: address)
            } label: {
                Label(FeedbackCopy.writeMail, systemImage: "envelope")
            }
            .accessibilityIdentifier("feedback.writeMail")
            if noMailApp {
                VStack(alignment: .leading, spacing: 8) {
                    Text(FeedbackCopy.noMailApp)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(address).textSelection(.enabled)
                    Button(FeedbackCopy.copyAddress) { UIPasteboard.general.string = address }
                }
                .accessibilityIdentifier("feedback.noMailApp")
            }
        }
    }

    @ViewBuilder
    private func issuesSections(_ url: URL) -> some View {
        Section {
            Text(FeedbackCopy.issuesIntro)
                .fixedSize(horizontal: false, vertical: true)
            Label {
                Text(FeedbackCopy.issuesWarning)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.bubble")
            }
            .accessibilityIdentifier("feedback.issuesWarning")
        }
        Section {
            Link(destination: url) {
                Label(FeedbackCopy.openIssues, systemImage: "arrow.up.right.square")
            }
            .accessibilityIdentifier("feedback.openIssues")
        }
    }

    /// Open the mail composer, or the `mailto:` link when Mail has no account; if nothing on the device
    /// takes the link either, show the address.
    private func write(to address: String) {
        let message = FeedbackMessage(to: address, diagnostics: includeDiagnostics ? .current : nil)
        if MFMailComposeViewController.canSendMail() {
            composing = message
        } else if let url = message.mailtoURL {
            openURL(url) { accepted in
                if !accepted { noMailApp = true }
            }
        } else {
            noMailApp = true
        }
    }
}

extension FeedbackMessage: Identifiable {
    var id: String { to + subject + body }
}

/// The system mail composer, prefilled. The user edits and sends (or cancels); the app never sends.
private struct MailComposeView: UIViewControllerRepresentable {
    let message: FeedbackMessage
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.mailComposeDelegate = context.coordinator
        composer.setToRecipients([message.to])
        composer.setSubject(message.subject)
        composer.setMessageBody(message.body, isHTML: false)
        return composer
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, @preconcurrency MFMailComposeViewControllerDelegate {
        let dismiss: DismissAction
        init(dismiss: DismissAction) { self.dismiss = dismiss }

        func mailComposeController(
            _ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?
        ) {
            dismiss()
        }
    }
}
