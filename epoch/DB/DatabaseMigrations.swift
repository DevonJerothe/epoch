import Foundation
import GRDB

nonisolated enum DatabaseMigrations {
    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_story_world") { db in
            try StoryRecord.migrateTable(db)
            try LocationRecord.migrateTable(db)
            try PlayerCharacterRecord.migrateTable(db)
            try ItemRecord.migrateTable(db)
            try NonPlayerCharacterRecord.migrateTable(db)
            try StoryMessageRecord.migrateTable(db)
            try PlayerInventoryRecord.migrateTable(db)
            try QuestRecord.migrateTable(db)
            try LoreItemRecord.migrateTable(db)
            try StoryMessageActionRecord.migrateTable(db)
            try StatusEffectRecord.migrateTable(db)
        }
        // GRDB runs each migration with foreign keys disabled, then checks them all before
        // committing, which the table rebuilds below rely on.
        migrator.registerMigration("v2_turn_orchestration") { db in
            try StoryRecord.migrateV2(db)
            try NonPlayerCharacterRecord.migrateV2(db)
            try ItemRecord.migrateV2(db)
            try WorldObjectRecord.migrateTable(db)
            try LocationExitRecord.migrateTable(db)
            try EntityAliasRecord.migrateTable(db)
            try PlayerInventoryRecord.migrateV2(db)
            try StoryMessageRecord.migrateV2(db)
            try EncounterRecord.migrateTable(db)
            try EncounterParticipantRecord.migrateTable(db)
            try EntityHandleRecord.migrateTable(db)
            try TurnRecord.migrateTable(db)
            try TurnActionRecord.migrateTable(db)
            try GameEventRecord.migrateTable(db)
            try assignV2Handles(db)
        }
        return migrator
    }

    /// Replaces `table` with the table `create` makes under the name it is passed, keeping every row
    /// of the listed columns. This is SQLite's procedure for changing constraints that `ALTER TABLE`
    /// cannot: create, copy, drop, rename. Dropping the old table drops its indexes; recreate them after.
    /// `converting` gives an SQL expression, over the old row, to copy into a column instead of its old value.
    /// Columns not listed take their defaults. Foreign keys must be disabled, as they are inside a migration.
    static func rebuild(
        _ table: String,
        in db: Database,
        copying columns: [String],
        converting conversions: [String: String] = [:],
        create: (String) throws -> Void
    ) throws {
        let replacement = "\(table)_rebuild"
        try create(replacement)
        let columnList = columns.map { $0.quotedDatabaseIdentifier }.joined(separator: ", ")
        let valueList = columns.map { conversions[$0] ?? $0.quotedDatabaseIdentifier }.joined(separator: ", ")
        try db.execute(sql: """
            INSERT INTO \(replacement.quotedDatabaseIdentifier) (\(columnList))
            SELECT \(valueList) FROM \(table.quotedDatabaseIdentifier)
            """)
        try db.drop(table: table)
        try db.rename(table: replacement, to: table)
    }

    /// An SQL expression that copies a v1 free-text column into an enum column: a value matching
    /// one of `allowed` (ignoring case and surrounding spaces) is kept, and anything else becomes `fallback`.
    static func enumValue(of column: String, allowed: [String], fallback: String) -> String {
        let normalized = "lower(trim(\(column.quotedDatabaseIdentifier)))"
        func literal(_ value: String) -> String { "'\(value.replacingOccurrences(of: "'", with: "''"))'" }
        let list = allowed.map(literal).joined(separator: ", ")
        return "CASE WHEN \(normalized) IN (\(list)) THEN \(normalized) ELSE \(literal(fallback)) END"
    }

    /// Gives every record that existed before v2 a handle, numbered per story and kind in creation order.
    /// Raw SQL rather than `EntityHandleRecord`, so this migration does not change if the record does.
    private static func assignV2Handles(_ db: Database) throws {
        let kinds = [
            ("pc", "player_character"),
            ("npc", "non_player_character"),
            ("item", "item"),
            ("loc", "location"),
            ("quest", "quest")
        ]
        for (kind, table) in kinds {
            let rows = try Row.fetchAll(db, sql: "SELECT storyId, id FROM \(table) ORDER BY storyId, createdAt, id")
            var lastNumberByStory: [String: Int] = [:]
            for row in rows {
                let storyId: String = row["storyId"]
                let recordId: String = row["id"]
                let number = lastNumberByStory[storyId, default: 0] + 1
                lastNumberByStory[storyId] = number
                try db.execute(
                    sql: "INSERT INTO entity_handle (id, storyId, kind, number, recordId) VALUES (?, ?, ?, ?, ?)",
                    arguments: [UUID().uuidString, storyId, kind, number, recordId]
                )
            }
        }
    }
}
