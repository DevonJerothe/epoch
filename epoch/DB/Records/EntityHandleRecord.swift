import Foundation
import GRDB

/// The kinds of record a model-facing handle can name. The raw value is the handle prefix.
nonisolated enum EntityHandleKind: String, Codable, Hashable, Sendable, CaseIterable {
    case playerCharacter = "pc"
    case nonPlayerCharacter = "npc"
    case item = "item"
    case worldObject = "obj"
    case location = "loc"
    case quest = "quest"

    var tableName: String {
        switch self {
        case .playerCharacter: PlayerCharacterRecord.databaseTableName
        case .nonPlayerCharacter: NonPlayerCharacterRecord.databaseTableName
        case .item: ItemRecord.databaseTableName
        case .worldObject: WorldObjectRecord.databaseTableName
        case .location: LocationRecord.databaseTableName
        case .quest: QuestRecord.databaseTableName
        }
    }
}

/// A short, story-scoped ID such as `npc_7` that the LLM uses in place of a UUID.
///
/// **What it is:** a machine ID for the model, not a name. Every NPC, item, world object, location,
/// player, and quest gets exactly one, assigned by the engine when the record is created
/// (`EntityHandleRecord.assign`). It never changes and is never reused, even after the record is deleted.
///
/// **What it's for:** the scene manifest, tool calls, and tool results show handles, never UUIDs.
/// The model reads `npc_3` in the manifest and calls `combat_action(targetId: "npc_3")`; the tool
/// adapter resolves it back to a UUID (`EntityHandleRecord.resolve`), and an unknown handle is
/// rejected as `INVALID_TARGET`. Handles save tokens (a UUID is 36 characters, in every manifest
/// and call), are hard for a model to garble, and stay valid in old transcripts and events.
///
/// Not to be confused with `EntityAliasRecord`: an alias is a name the *player* might use
/// ("the keeper"); the model uses aliases to work out *which* handle the player means.
/// See `docs/turn-orchestration-plan.md` §3 and `docs/database.md`, Entity handles.
nonisolated struct EntityHandle: Hashable, Sendable, CustomStringConvertible, LosslessStringConvertible {
    var kind: EntityHandleKind
    var number: Int

    init(kind: EntityHandleKind, number: Int) {
        self.kind = kind
        self.number = number
    }

    /// Parses `<prefix>_<number>`. Returns nil for an unknown prefix, a non-positive number, or any other shape.
    init?(_ description: String) {
        let parts = description.split(separator: "_", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let kind = EntityHandleKind(rawValue: String(parts[0])),
              parts[1].allSatisfy({ $0.isASCII && $0.isNumber }),
              !parts[1].hasPrefix("0"),
              let number = Int(parts[1]),
              number > 0
        else { return nil }
        self.init(kind: kind, number: number)
    }

    var description: String { "\(kind.rawValue)_\(number)" }
}

nonisolated struct EntityHandleRecord: EpochRecord {
    static let databaseTableName = "entity_handle"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var kind: EntityHandleKind
    var number: Int
    /// The ID of a row in `kind.tableName`. Not a foreign key: the handle outlives its record and is never reused.
    var recordId: UUID

    var handle: EntityHandle { EntityHandle(kind: kind, number: number) }

    /// Returns the record's handle, assigning the next number for its kind if it has none.
    /// Call inside the write transaction that creates the record.
    static func assign(_ kind: EntityHandleKind, recordId: UUID, storyId: UUID, in db: Database) throws -> EntityHandle {
        if let existing = try handle(for: recordId, kind: kind, storyId: storyId, in: db) {
            return existing
        }
        // `recordId` has no foreign key, so check the record belongs to this story here.
        let recordExists = try Bool.fetchOne(
            db,
            sql: "SELECT EXISTS (SELECT 1 FROM \(kind.tableName) WHERE id = ? AND storyId = ?)",
            arguments: [recordId.uuidString, storyId.uuidString]
        ) ?? false
        guard recordExists else {
            throw AppDBError.invalidRelationship("No \(kind.tableName) record \(recordId) in story \(storyId).")
        }
        let lastNumber = try Int.fetchOne(
            db,
            sql: "SELECT MAX(number) FROM \(databaseTableName) WHERE storyId = ? AND kind = ?",
            arguments: [storyId.uuidString, kind.rawValue]
        ) ?? 0
        let record = EntityHandleRecord(storyId: storyId, kind: kind, number: lastNumber + 1, recordId: recordId)
        try record.insert(db)
        return record.handle
    }

    /// The record a handle names in this story, or nil if it was never assigned there.
    /// The record itself may have been deleted since.
    static func resolve(_ handle: EntityHandle, storyId: UUID, in db: Database) throws -> UUID? {
        try filter(Column("storyId") == storyId.uuidString)
            .filter(Column("kind") == handle.kind.rawValue)
            .filter(Column("number") == handle.number)
            .fetchOne(db)?
            .recordId
    }

    static func handle(for recordId: UUID, kind: EntityHandleKind, storyId: UUID, in db: Database) throws -> EntityHandle? {
        try filter(Column("storyId") == storyId.uuidString)
            .filter(Column("kind") == kind.rawValue)
            .filter(Column("recordId") == recordId.uuidString)
            .fetchOne(db)?
            .handle
    }

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("kind", .text).notNull()
                .check { ["pc", "npc", "item", "obj", "loc", "quest"].contains($0) }
            t.column("number", .integer).notNull()
                .check { $0 > 0 }
            t.column("recordId", .text).notNull()
            t.uniqueKey(["storyId", "kind", "number"])
            t.uniqueKey(["storyId", "kind", "recordId"])
        }
    }
}
