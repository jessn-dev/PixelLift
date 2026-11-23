import Foundation
import SwiftData

/// SwiftData schema versioning (design entry #45). Every release has a
/// versioned schema and a migration plan from day one.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [EventRecord.self, Meta.self, ProgramView.self, VersionView.self, SessionView.self,
         SetView.self, ActivityView.self, RotationState.self]
    }
}

enum WorkoutMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum StoreFactory {
    /// Application Support (included in iCloud backup).
    static var storeURL: URL {
        URL.applicationSupportDirectory.appending(path: "Workout.store")
    }

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = inMemory
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            : ModelConfiguration(schema: schema, url: storeURL)
        if !inMemory {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            backupBeforeMigration()
        }
        return try ModelContainer(for: schema, migrationPlan: WorkoutMigrationPlan.self, configurations: config)
    }

    /// Copies the store file before opening it, so a failed migration can be
    /// undone. Only the latest copy is kept.
    private static func backupBeforeMigration() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storeURL.path(percentEncoded: false)) else { return }
        let backup = storeURL.appendingPathExtension("backup")
        try? fm.removeItem(at: backup)
        try? fm.copyItem(at: storeURL, to: backup)
    }

    /// UI tests: start from an empty store.
    static func deleteStore() {
        let fm = FileManager.default
        for suffix in ["", "-shm", "-wal"] {
            try? fm.removeItem(at: URL(filePath: storeURL.path(percentEncoded: false) + suffix))
        }
    }
}
