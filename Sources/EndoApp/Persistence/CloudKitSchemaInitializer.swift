// DEBUG-only developer tool: creates the CloudKit *Development* schema for every SwiftData model so it
// can be deployed to Production in the CloudKit Console ("Deploy Schema Changes…").
//
// Why: SwiftData's CloudKit mirroring only creates record types lazily for records it actually
// exports, and CloudKit Production never creates types on its own. Without a deployed schema, sync
// silently fails for App Store users. Apple's documented fix is `initializeCloudKitSchema()` on an
// `NSPersistentCloudKitContainer` built from the SwiftData models.
//
// Run: a Debug build on a device/Simulator signed in to iCloud, with launch argument
// `-initialize-cloudkit-schema`. It uses a throwaway store in the temporary directory, so the user's
// real store is never touched. Compiled out of Release builds entirely.
#if DEBUG
import CoreData
import Foundation
import SwiftData

enum CloudKitSchemaInitializer {
    static let launchArgument = "-initialize-cloudkit-schema"

    static func runIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains(launchArgument) else { return }
        do {
            try initialize()
            print("✅ OpenEndo: CloudKit Development schema initialized.")
        } catch {
            print("❌ OpenEndo: CloudKit schema initialization failed: \(error)")
        }
    }

    private static func initialize() throws {
        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("cloudkit-schema-init-\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + suffix))
            }
        }

        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: CurrentSchema.models) else {
            throw InitError.modelUnavailable
        }

        let description = NSPersistentStoreDescription(url: storeURL)
        description.cloudKitContainerOptions =
            NSPersistentCloudKitContainerOptions(containerIdentifier: "iCloud.app.openendo.ios")
        description.shouldAddStoreAsynchronously = false

        let container = NSPersistentCloudKitContainer(name: "OpenEndoSchemaInit", managedObjectModel: model)
        container.persistentStoreDescriptions = [description]

        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }

        try container.initializeCloudKitSchema()

        for store in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(store)
        }
    }

    enum InitError: Error { case modelUnavailable }
}
#endif
