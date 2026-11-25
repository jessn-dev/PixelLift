import Foundation
import SwiftData
import Testing
@testable import WorkoutApp

/// The store survives closing and reopening with the versioned schema
/// (harness for future migration stages).
@MainActor
struct MigrationTests {
    @Test func reopenKeepsTheDiary() throws {
        let url = tempDir().appending(path: "m.store")
        let schema = Schema(versionedSchema: SchemaV1.self)
        do {
            let c = try ModelContainer(for: schema, migrationPlan: WorkoutMigrationPlan.self,
                                       configurations: ModelConfiguration(schema: schema, url: url))
            let store = EventStore(context: ModelContext(c))
            try store.append(programEvents())
        }
        let c2 = try ModelContainer(for: schema, migrationPlan: WorkoutMigrationPlan.self,
                                    configurations: ModelConfiguration(schema: schema, url: url))
        let reopened = EventStore(context: ModelContext(c2))
        #expect(try reopened.allEvents().count == 2)
        #expect(try reopened.activeVersion() != nil)
    }
}
