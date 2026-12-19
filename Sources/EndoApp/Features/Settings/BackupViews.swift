// GitHub issue #31 — the two sheets behind "Create encrypted backup" and "Restore from a backup" in
// Settings. The backup file uses the same format as the Android app (see `BackupCodec`).
//
// Nothing leaves the app here: the export hands the encrypted bytes to the system's file exporter and
// the user picks where to save them; the import reads a file the user picked.
import SwiftUI
import SwiftData

enum BackupCopy {
    static let minPassphraseLength = 8

    static var create: String { String(localized: "Create encrypted backup") }
    static var restore: String { String(localized: "Restore from a backup") }
    static var choosePassphrase: String { String(localized: "Choose a passphrase") }
    static var repeatPassphrase: String { String(localized: "Repeat the passphrase") }
    static var enterPassphrase: String { String(localized: "Passphrase of this backup") }
    static var tooShort: String { String(localized: "At least 8 characters.") }
    static var mismatch: String { String(localized: "The two passphrases don't match.") }
    static var cannotRecover: String {
        String(localized: "Your passphrase cannot be recovered. If it is lost, this file cannot be opened. The app does not store it.")
    }
    static var createAction: String { String(localized: "Create backup") }
    static var restoreAction: String { String(localized: "Restore") }
    static var preparing: String { String(localized: "Preparing your backup…") }
    static var opening: String { String(localized: "Opening your file…") }
    static var saved: String { String(localized: "Your backup is saved.") }
    static var createFailed: String { String(localized: "The backup could not be created. Nothing was saved.") }
    static var notABackup: String { String(localized: "This doesn't look like an OpenEndo backup.") }
    static var wrongPassphrase: String { String(localized: "That passphrase didn't match, or the file is damaged.") }
    static var tooNew: String { String(localized: "This backup was made by a newer version of the app.") }
    static var unreadable: String { String(localized: "The file could not be read.") }
    static var restoreFailed: String { String(localized: "The backup could not be restored. Nothing was changed.") }
    static var mergeNote: String {
        String(localized: "Entries already on this device are kept. Days that are in both are merged.")
    }
    static var restoredGeneric: String { String(localized: "The backup was restored.") }
    static func restored(days: Int) -> String {
        switch days {
        case 0: return restoredGeneric
        case 1: return String(localized: "Restored entries for 1 day.")
        default: return String(localized: "Restored entries for \(days) days.")
        }
    }
    static var footer: String {
        String(localized: "The backup file is encrypted with your passphrase and also opens in the Android app.")
    }

    static func message(for error: BackupError) -> String {
        switch error {
        case .notAnExport: return notABackup
        case .wrongPassphrase: return wrongPassphrase
        case .unsupported: return tooNew
        }
    }
}

// MARK: - Export

struct BackupExportSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var passphrase = ""
    @State private var repeated = ""
    @State private var working = false
    @State private var document: BackupDocument?
    @State private var showingExporter = false
    @State private var message: String?
    @State private var done = false

    private var tooShort: Bool { passphrase.count < BackupCopy.minPassphraseLength }
    private var mismatch: Bool { !repeated.isEmpty && repeated != passphrase }
    private var ready: Bool { !tooShort && repeated == passphrase && !working }

    var body: some View {
        Form {
            Section {
                SecureField(BackupCopy.choosePassphrase, text: $passphrase)
                    .textContentType(.newPassword)
                    .accessibilityIdentifier("backup.export.passphrase")
                SecureField(BackupCopy.repeatPassphrase, text: $repeated)
                    .textContentType(.newPassword)
                    .accessibilityIdentifier("backup.export.repeat")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if !passphrase.isEmpty && tooShort { Text(BackupCopy.tooShort) }
                    if mismatch {
                        Text(BackupCopy.mismatch).accessibilityIdentifier("backup.export.mismatch")
                    }
                    Text(BackupCopy.cannotRecover)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Button(BackupCopy.createAction, action: create)
                    .disabled(!ready)
                    .accessibilityIdentifier("backup.export.create")
                if working {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(BackupCopy.preparing).foregroundStyle(.secondary)
                    }
                }
                if let message {
                    Text(message)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("backup.export.message")
                }
            }
        }
        .navigationTitle(BackupCopy.createAction)   // the short form: the long one is cut off next to Cancel
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(done ? String(localized: "Close") : String(localized: "Cancel")) { dismiss() }
            }
        }
        .fileExporter(
            isPresented: $showingExporter,
            document: document,
            contentType: .data,
            defaultFilename: "openendo-backup-\(Date.now.formatted(.iso8601.year().month().day())).enc"
        ) { result in
            document = nil
            if case .success = result {
                message = BackupCopy.saved
                done = true
                passphrase = ""
                repeated = ""
            }
        }
    }

    /// Read the store on the main actor, encrypt off it (the key derivation takes a moment), then check
    /// that the bytes open again with the same passphrase before offering them to save.
    private func create() {
        guard ready else { return }
        message = nil
        guard let envelope = try? BackupService.makeEnvelope(context: modelContext) else {
            message = BackupCopy.createFailed
            return
        }
        working = true
        let secret = passphrase
        Task {
            let data = await Task.detached(priority: .userInitiated) { () -> Data? in
                guard let bytes = try? BackupCodec.encode(envelope, passphrase: secret),
                      case .success(let readBack) = BackupCodec.decode(bytes, passphrase: secret),
                      readBack == envelope else { return nil }
                return bytes
            }.value
            working = false
            guard let data else {
                message = BackupCopy.createFailed
                return
            }
            document = BackupDocument(data: data)
            showingExporter = true
        }
    }
}

// MARK: - Import

struct BackupImportSheet: View {
    /// The bytes of the file the user picked.
    let fileData: Data
    /// Called after a successful restore, so the caller can refresh what it shows.
    let onRestored: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var passphrase = ""
    @State private var working = false
    @State private var message: String?
    @State private var done = false

    var body: some View {
        Form {
            Section {
                SecureField(BackupCopy.enterPassphrase, text: $passphrase)
                    .textContentType(.password)
                    .accessibilityIdentifier("backup.import.passphrase")
            } footer: {
                Text(BackupCopy.mergeNote).fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Button(BackupCopy.restoreAction, action: restore)
                    .disabled(passphrase.isEmpty || working || done)
                    .accessibilityIdentifier("backup.import.restore")
                if working {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(BackupCopy.opening).foregroundStyle(.secondary)
                    }
                }
                if let message {
                    Text(message)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("backup.import.message")
                }
            }
        }
        .navigationTitle(BackupCopy.restoreAction)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(done ? String(localized: "Close") : String(localized: "Cancel")) { dismiss() }
            }
        }
    }

    private func restore() {
        message = nil
        working = true
        let secret = passphrase
        let bytes = fileData
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                BackupCodec.decode(bytes, passphrase: secret)
            }.value
            working = false
            switch result {
            case .failure(let error):
                message = BackupCopy.message(for: error)
            case .success(let envelope):
                do {
                    let summary = try BackupService.restore(envelope, into: modelContext)
                    message = BackupCopy.restored(days: summary.days)
                    done = true
                    passphrase = ""
                    onRestored()
                } catch {
                    message = BackupCopy.restoreFailed
                }
            }
        }
    }
}
