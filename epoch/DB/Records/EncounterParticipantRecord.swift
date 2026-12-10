import Foundation
import GRDB

nonisolated struct EncounterParticipantRecord: EpochRecord {
    static let databaseTableName = "encounter_participant"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let encounter = belongsTo(EncounterRecord.self, using: ForeignKey(["encounterId"], to: ["id"]))
    static let playerCharacter = belongsTo(PlayerCharacterRecord.self, using: ForeignKey(["playerCharacterId"], to: ["id"]))
    static let nonPlayerCharacter = belongsTo(NonPlayerCharacterRecord.self, using: ForeignKey(["nonPlayerCharacterId"], to: ["id"]))

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var encounterId: UUID
    var playerCharacterId: UUID? = nil
    var nonPlayerCharacterId: UUID? = nil
    var side: EncounterSide
    var status: EncounterParticipantStatus = .active
    var initiative: Int = 0
    var turnPosition: Int

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("encounterId", .text).notNull()
            t.column("playerCharacterId", .text)
            t.column("nonPlayerCharacterId", .text)
            t.column("side", .text).notNull()
                .check { ["ally", "enemy", "neutral"].contains($0) }
            t.column("status", .text).notNull()
                .check { ["active", "fled", "defeated"].contains($0) }
                .defaults(to: "active")
            t.column("initiative", .integer).notNull()
                .defaults(to: 0)
            t.column("turnPosition", .integer).notNull()
                .check { $0 >= 0 }
            t.uniqueKey(["storyId", "id"])
            t.foreignKey(["encounterId"], references: EncounterRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "encounterId"], references: EncounterRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["playerCharacterId"], references: PlayerCharacterRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "playerCharacterId"], references: PlayerCharacterRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["nonPlayerCharacterId"], references: NonPlayerCharacterRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "nonPlayerCharacterId"], references: NonPlayerCharacterRecord.databaseTableName, columns: ["storyId", "id"])
            t.check(
                (Column("playerCharacterId") != nil && Column("nonPlayerCharacterId") == nil)
                || (Column("playerCharacterId") == nil && Column("nonPlayerCharacterId") != nil)
            )
            t.uniqueKey(["encounterId", "turnPosition"])
            t.uniqueKey(["encounterId", "playerCharacterId"])
            t.uniqueKey(["encounterId", "nonPlayerCharacterId"])
        }

        try db.create(index: "encounter_participant_storyId", on: databaseTableName, columns: ["storyId"])
        try db.create(index: "encounter_participant_playerCharacterId", on: databaseTableName, columns: ["playerCharacterId"])
        try db.create(index: "encounter_participant_nonPlayerCharacterId", on: databaseTableName, columns: ["nonPlayerCharacterId"])
    }
}
