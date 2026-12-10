import Foundation
import GRDB

nonisolated struct EncounterRecord: EpochRecord {
    static let databaseTableName = "encounter"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let location = belongsTo(LocationRecord.self, using: ForeignKey(["locationId"], to: ["id"]))
    static let participants = hasMany(EncounterParticipantRecord.self, using: ForeignKey(["encounterId"], to: ["id"])).forKey("participants")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var locationId: UUID? = nil
    var status: EncounterStatus = .active
    var round: Int = 1
    /// The `turnPosition` of the participant whose turn it is.
    var turnPosition: Int = 0

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("locationId", .text)
            t.column("status", .text).notNull()
                .check { ["active", "resolved"].contains($0) }
                .defaults(to: "active")
            t.column("round", .integer).notNull()
                .check { $0 >= 1 }
                .defaults(to: 1)
            t.column("turnPosition", .integer).notNull()
                .check { $0 >= 0 }
                .defaults(to: 0)
            t.uniqueKey(["storyId", "id"])
            t.foreignKey(["locationId"], references: LocationRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
            t.foreignKey(["storyId", "locationId"], references: LocationRecord.databaseTableName, columns: ["storyId", "id"])
        }

        try db.create(index: "encounter_storyId", on: databaseTableName, columns: ["storyId"])
        try db.create(index: "encounter_locationId", on: databaseTableName, columns: ["locationId"])
        try db.create(
            index: "encounter_one_active_per_story",
            on: databaseTableName,
            columns: ["storyId"],
            unique: true,
            condition: Column("status") == "active"
        )
    }
}
