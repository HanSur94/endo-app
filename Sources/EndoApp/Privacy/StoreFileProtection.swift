// The data-protection class of the stores on disk (issue #42).
//
// Both stores (the synced one and `OpenEndoLocal.store`) are set to
// `completeUntilFirstUserAuthentication`: encrypted with a key that is only available after the device
// has been unlocked once since it was switched on.
//
// Why not `complete` (unreadable whenever the device is locked), which sounds safer:
//   • iCloud sync wakes the app in the background with a silent push (`remote-notification`) and
//     imports into the store. That happens while the phone lies locked on the table. With `complete`
//     the import could not read or write the store, and sync would only ever catch up while the app is
//     open.
//   • The app builds its stores when it is launched, also for such a background wake-up. A store that
//     cannot be opened is treated as unreadable (`StoreBootstrap`): the local-only store is set aside
//     and a fresh one is started. With `complete`, a wake-up on a locked phone would look exactly like
//     a broken store. Keeping the user's log is worth more than the stricter class.
// The report PDF, which only exists while the app is in front, does get `complete`
// (`ReportPDFRenderer.renderToTempFile`). The optional app lock covers the case of an unlocked phone
// in someone else's hand.
//
// iOS already gives an app's files this class by default. Setting it here makes it a stated property
// of the stores instead of an assumption, and keeps it so if the project's default class ever changes.
import Foundation
import SwiftData

enum StoreFileProtection {
    static let storeClass = FileProtectionType.completeUntilFirstUserAuthentication

    /// The store file and the two SQLite files that live beside it.
    static func files(of store: URL) -> [URL] {
        ["", "-wal", "-shm"].map { URL(fileURLWithPath: store.path + $0) }
    }

    /// Set the class on the store's files that exist. Returns the files it was set on. Best effort: a
    /// file that cannot be changed is skipped (the Simulator, for one, has no data protection).
    @discardableResult
    static func apply(to store: URL, fileManager: FileManager = .default) -> [URL] {
        files(of: store).filter { file in
            guard fileManager.fileExists(atPath: file.path) else { return false }
            return (try? fileManager.setAttributes([.protectionKey: storeClass], ofItemAtPath: file.path)) != nil
        }
    }

    /// The on-disk stores of `container` (none for an in-memory container).
    static func apply(to container: ModelContainer) {
        for configuration in container.configurations where !configuration.isStoredInMemoryOnly {
            apply(to: configuration.url)
        }
    }
}
