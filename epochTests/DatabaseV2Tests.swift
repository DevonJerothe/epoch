import Foundation
import GRDB
import Testing
@testable import epoch

/// The `v2_turn_orchestration` schema: migration, holders, handles, and turn records.
@MainActor
struct DatabaseV2Tests {
    /// The tavern scene from the plan: a dagger on a table, a guard with health, and an exit to the courtyard.
    private nonisolated struct Tavern: Sendable {
        let story = StoryModel(title: "Ash Lantern")
        let tavern: LocationModel
        let courtyard: LocationModel
        let player: PlayerCharacterModel
        let guardNPC: NonPlayerCharacterModel
        let dagger: ItemModel
        let table: WorldObjectModel
        let daggerOnTable: PlayerInventoryModel
        let sideDoor: LocationExitModel

        init() {
            tavern = LocationModel(storyId: story.id, name: "Ash Lantern")
            courtyard = LocationModel(storyId: story.id, name: "Courtyard")
            player = PlayerCharacterModel(storyId: story.id, name: "Ari", locationId: tavern.id)
            guardNPC = NonPlayerCharacterModel(storyId: story.id, name: "Gate guard", disposition: .unfriendly, health: 18, maxHealth: 20, locationId: tavern.id)
            dagger = ItemModel(storyId: story.id, name: "Dagger", category: .weapon, effects: ["damage": 4])
            table = WorldObjectModel(storyId: story.id, locationId: tavern.id, name: "Table", kind: .surface)
            daggerOnTable = PlayerInventoryModel(storyId: story.id, containerObjectId: table.id, itemId: dagger.id)
            sideDoor = LocationExitModel(storyId: story.id, fromLocationId: tavern.id, toLocationId: courtyard.id, name: "side door")
        }

        func save(in database: DBManager) async throws {
            try await database.write { db in
                try story.record.insert(db)
                try tavern.record.insert(db)
                try courtyard.record.insert(db)
                try player.record.insert(db)
                try guardNPC.record.insert(db)
                try dagger.record.insert(db)
                try table.record.insert(db)
                try daggerOnTable.record.insert(db)
                try sideDoor.record.insert(db)
            }
        }
    }

    @Test func freshDatabaseMigratesThroughV1AndV2() async throws {
        let database = try await DBManager(path: ":memory:")
        try await database.read { (db: Database) throws -> Void in
            let applied = try DatabaseMigrations.migrator().appliedIdentifiers(db)
            #expect(applied == ["v1_story_world", "v2_turn_orchestration"])
            #expect(try Row.fetchAll(db, sql: "PRAGMA foreign_key_check").isEmpty)
            for table in [
                "world_object", "location_exit", "entity_alias", "entity_handle", "encounter",
                "encounter_participant", "turn", "turn_action", "game_event"
            ] {
                #expect(try db.tableExists(table), "\(table) missing")
            }
            #expect(try !db.tableExists("player_inventory_rebuild"))
            #expect(try db.indexes(on: "player_inventory").contains { $0.name == "player_inventory_equipment_slot" })
            #expect(try db.indexes(on: "story_message").contains { $0.name == "story_message_order" })
        }
    }

    /// Existing v1 rows survive the table rebuilds, keep their links, and get handles.
    @Test func v2PreservesV1DataAndAssignsHandles() throws {
        let queue = try DatabaseQueue()
        let migrator = DatabaseMigrations.migrator()
        try migrator.migrate(queue, upTo: "v1_story_world")
        let storyId = UUID().uuidString
        let playerId = UUID().uuidString
        let npcId = UUID().uuidString
        let firstItemId = UUID().uuidString
        let secondItemId = UUID().uuidString
        let inventoryId = UUID().uuidString
        let messageId = UUID().uuidString
        try queue.write { db in
            try db.execute(sql: "INSERT INTO story (id, title) VALUES (?, 'Old save')", arguments: [storyId])
            try db.execute(sql: "INSERT INTO player_character (id, storyId, name) VALUES (?, ?, 'Ari')", arguments: [playerId, storyId])
            try db.execute(sql: "INSERT INTO non_player_character (id, storyId, name, disposition) VALUES (?, ?, 'Ilya', ' Friendly ')", arguments: [npcId, storyId])
            try db.execute(sql: "INSERT INTO item (id, storyId, name, category, rarity, createdAt) VALUES (?, ?, 'Lantern', 'light source', 'Rare', '2026-01-01 00:00:00')", arguments: [firstItemId, storyId])
            try db.execute(sql: "INSERT INTO item (id, storyId, name, createdAt) VALUES (?, ?, 'Sword', '2026-01-02 00:00:00')", arguments: [secondItemId, storyId])
            try db.execute(
                sql: "INSERT INTO player_inventory (id, storyId, playerCharacterId, itemId, equipmentSlot) VALUES (?, ?, ?, ?, 'hand')",
                arguments: [inventoryId, storyId, playerId, secondItemId]
            )
            try db.execute(sql: "INSERT INTO story_message (id, storyId, actor, text) VALUES (?, ?, 1, 'Hello')", arguments: [messageId, storyId])
            try db.execute(
                sql: "INSERT INTO story_message_action (id, storyId, storyMessageId, title) VALUES (?, ?, ?, 'Wave')",
                arguments: [UUID().uuidString, storyId, messageId]
            )
        }

        try migrator.migrate(queue)

        try queue.read { db in
            #expect(try Row.fetchAll(db, sql: "PRAGMA foreign_key_check").isEmpty)
            let inventory = try #require(try PlayerInventoryRecord.fetchOne(db))
            #expect(inventory.id.uuidString == inventoryId)
            #expect(inventory.playerCharacterId?.uuidString == playerId)
            #expect(inventory.equipmentSlot == "hand")
            #expect(inventory.locationId == nil && inventory.containerObjectId == nil)
            let message = try #require(try StoryMessageRecord.fetchOne(db))
            #expect(message.text == "Hello")
            let actions = try message.request(for: StoryMessageRecord.actions).fetchAll(db)
            #expect(actions.map(\.title) == ["Wave"])
            let npc = try #require(try NonPlayerCharacterRecord.fetchOne(db))
            #expect(npc.health == 100 && npc.maxHealth == 100)
            #expect(npc.lifecycle == .tracked && npc.origin == .authored)
            // Free-text v1 values map onto the enums; unknown ones take the default.
            #expect(npc.disposition == .friendly)
            let lantern = try #require(try ItemRecord.filter(Column("id") == firstItemId).fetchOne(db))
            #expect(lantern.category == .miscellaneous && lantern.rarity == .rare)
            // Rows that other tables reference survive their table's rebuild.
            #expect(try PlayerInventoryRecord.fetchOne(db)?.itemId.uuidString == secondItemId)
            #expect(try StoryRecord.fetchOne(db)?.revision == 0)

            let story = try #require(UUID(uuidString: storyId))
            #expect(try EntityHandleRecord.resolve(EntityHandle(kind: .playerCharacter, number: 1), storyId: story, in: db)?.uuidString == playerId)
            #expect(try EntityHandleRecord.resolve(EntityHandle(kind: .nonPlayerCharacter, number: 1), storyId: story, in: db)?.uuidString == npcId)
            // Numbered in creation order.
            #expect(try EntityHandleRecord.resolve(EntityHandle(kind: .item, number: 1), storyId: story, in: db)?.uuidString == firstItemId)
            #expect(try EntityHandleRecord.resolve(EntityHandle(kind: .item, number: 2), storyId: story, in: db)?.uuidString == secondItemId)
        }
        try queue.write { db in
            try db.execute(sql: "UPDATE story_message SET status = 5")
        }
    }

    @Test func representsDaggerOnTableGuardWithHealthAndExit() async throws {
        let database = try await DBManager(path: ":memory:")
        let scene = Tavern()
        try await scene.save(in: database)
        try await database.read { (db: Database) throws -> Void in
            let table = try #require(try WorldObjectRecord.fetchOne(db))
            let contents = try table.request(for: WorldObjectRecord.contents).fetchAll(db)
            #expect(contents.map(\.itemId) == [scene.dagger.id])
            let guardNPC = try #require(try NonPlayerCharacterRecord.fetchOne(db))
            #expect(NonPlayerCharacterModel(record: guardNPC).health == 18)
            let tavern = try #require(try LocationRecord.filter(Column("id") == scene.tavern.id.uuidString).fetchOne(db))
            let exits = try tavern.request(for: LocationRecord.exits).fetchAll(db)
            #expect(exits.map(\.toLocationId) == [scene.courtyard.id])
        }

        // Taking the dagger moves the stack to the player; the item ID does not change.
        var taken = scene.daggerOnTable
        taken.containerObjectId = nil
        taken.playerCharacterId = scene.player.id
        taken.equipmentSlot = "main_hand"
        try await RecordRepository<PlayerInventoryRecord>(database: database).save(taken.record)
        let stored = try #require(try await RecordRepository<PlayerInventoryRecord>(database: database).get(id: taken.id))
        #expect(stored.itemId == scene.dagger.id && stored.containerObjectId == nil)

        for sql in [
            "UPDATE non_player_character SET health = maxHealth + 1",
            "UPDATE non_player_character SET health = -1",
            "UPDATE non_player_character SET priceModifier = 0",
            "UPDATE non_player_character SET lifecycle = 'ambient'",
            "UPDATE non_player_character SET disposition = 'grumpy'",
            "UPDATE item SET category = 'Weapon'",
            "UPDATE item SET rarity = 'mythic'",
            "UPDATE world_object SET kind = 'table'",
            "UPDATE world_object SET state = 'ajar'",
            "UPDATE world_object SET origin = 'invented'",
            "UPDATE location_exit SET toLocationId = fromLocationId",
            "UPDATE story SET revision = -1"
        ] {
            await #expect(throws: DatabaseError.self, "\(sql)") { try await database.write { db in try db.execute(sql: sql) } }
        }
        let duplicateExit = LocationExitModel(storyId: scene.story.id, fromLocationId: scene.tavern.id, toLocationId: scene.courtyard.id, name: "side door")
        await #expect(throws: DatabaseError.self) { try await database.write { db in try duplicateExit.record.insert(db) } }
    }

    @Test func inventoryRequiresExactlyOneHolder() async throws {
        let database = try await DBManager(path: ":memory:")
        let scene = Tavern()
        try await scene.save(in: database)
        let sword = ItemModel(storyId: scene.story.id, name: "Sword")
        try await database.write { db in try sword.record.insert(db) }
        let repository = RecordRepository<PlayerInventoryRecord>(database: database)

        let noHolder = PlayerInventoryModel(storyId: scene.story.id, itemId: sword.id)
        await #expect(throws: DatabaseError.self) { try await repository.save(noHolder.record) }
        let invalidHolders: [PlayerInventoryModel] = [
            PlayerInventoryModel(storyId: scene.story.id, playerCharacterId: scene.player.id, locationId: scene.tavern.id, itemId: sword.id),
            PlayerInventoryModel(storyId: scene.story.id, nonPlayerCharacterId: scene.guardNPC.id, containerObjectId: scene.table.id, itemId: sword.id),
            PlayerInventoryModel(storyId: scene.story.id, locationId: scene.tavern.id, containerObjectId: scene.table.id, itemId: sword.id),
            PlayerInventoryModel(storyId: scene.story.id, playerCharacterId: scene.player.id, nonPlayerCharacterId: scene.guardNPC.id, itemId: sword.id)
        ]
        for invalid in invalidHolders {
            await #expect(throws: DatabaseError.self) { try await repository.save(invalid.record) }
        }
        // A location or object holder cannot equip.
        let equippedOnFloor = PlayerInventoryModel(storyId: scene.story.id, locationId: scene.tavern.id, itemId: sword.id, equipmentSlot: "hand")
        await #expect(throws: DatabaseError.self) { try await repository.save(equippedOnFloor.record) }

        let onFloor = PlayerInventoryModel(storyId: scene.story.id, locationId: scene.tavern.id, itemId: sword.id, quantity: 2)
        try await repository.save(onFloor.record)
        // One stack per holder and item.
        let secondStack = PlayerInventoryModel(storyId: scene.story.id, locationId: scene.tavern.id, itemId: sword.id)
        await #expect(throws: DatabaseError.self) { try await repository.save(secondStack.record) }

        // Deleting the table deletes what it holds; deleting the location deletes the rest.
        try await RecordRepository<WorldObjectRecord>(database: database).delete(id: scene.table.id)
        #expect(try await repository.get(id: scene.daggerOnTable.id) == nil)
        try await RecordRepository<LocationRecord>(database: database).delete(id: scene.tavern.id)
        #expect(try await repository.get(id: onFloor.id) == nil)
        #expect(try await RecordRepository<LocationExitRecord>(database: database).getAll().isEmpty)
    }

    @Test func handlesRoundTripAndAreUniquePerStory() async throws {
        let database = try await DBManager(path: ":memory:")
        let scene = Tavern()
        try await scene.save(in: database)
        let other = StoryModel(title: "Elsewhere")
        let otherNPC = NonPlayerCharacterModel(storyId: other.id, name: "Mara")
        try await database.write { db in
            try other.record.insert(db)
            try otherNPC.record.insert(db)
        }

        try await database.write { db in
            let storyId = scene.story.id
            let guardHandle = try EntityHandleRecord.assign(.nonPlayerCharacter, recordId: scene.guardNPC.id, storyId: storyId, in: db)
            #expect(guardHandle.description == "npc_1")
            #expect(try EntityHandleRecord.assign(.nonPlayerCharacter, recordId: scene.guardNPC.id, storyId: storyId, in: db) == guardHandle)
            #expect(try EntityHandleRecord.assign(.item, recordId: scene.dagger.id, storyId: storyId, in: db).description == "item_1")
            #expect(try EntityHandleRecord.assign(.worldObject, recordId: scene.table.id, storyId: storyId, in: db).description == "obj_1")

            let parsed = try #require(EntityHandle("npc_1"))
            #expect(try EntityHandleRecord.resolve(parsed, storyId: storyId, in: db) == scene.guardNPC.id)
            #expect(try EntityHandleRecord.handle(for: scene.guardNPC.id, kind: .nonPlayerCharacter, storyId: storyId, in: db) == guardHandle)
            // The same handle in another story names a different record.
            #expect(try EntityHandleRecord.resolve(parsed, storyId: other.id, in: db) == nil)
            #expect(try EntityHandleRecord.assign(.nonPlayerCharacter, recordId: otherNPC.id, storyId: other.id, in: db).description == "npc_1")
            #expect(try EntityHandleRecord.resolve(parsed, storyId: other.id, in: db) == otherNPC.id)
            #expect(try EntityHandleRecord.resolve(EntityHandle(kind: .nonPlayerCharacter, number: 99), storyId: storyId, in: db) == nil)
        }

        // A record from another story, or of another kind, cannot be given a handle here.
        await #expect(throws: AppDBError.self) {
            try await database.write { db in
                _ = try EntityHandleRecord.assign(.nonPlayerCharacter, recordId: otherNPC.id, storyId: scene.story.id, in: db)
            }
        }
        await #expect(throws: AppDBError.self) {
            try await database.write { db in
                _ = try EntityHandleRecord.assign(.item, recordId: scene.guardNPC.id, storyId: scene.story.id, in: db)
            }
        }
        // The database rejects a second record under one handle, and a second handle for one record.
        await #expect(throws: DatabaseError.self) {
            try await database.write { db in
                try EntityHandleRecord(storyId: scene.story.id, kind: .nonPlayerCharacter, number: 1, recordId: UUID()).insert(db)
            }
        }
        await #expect(throws: DatabaseError.self) {
            try await database.write { db in
                try EntityHandleRecord(storyId: scene.story.id, kind: .nonPlayerCharacter, number: 2, recordId: scene.guardNPC.id).insert(db)
            }
        }

        // Deleting the guard keeps its handle reserved; the next NPC gets a new number.
        try await RecordRepository<NonPlayerCharacterRecord>(database: database).delete(id: scene.guardNPC.id)
        let mason = NonPlayerCharacterModel(storyId: scene.story.id, name: "Mason", origin: .introduced)
        let masonHandle = try await database.write { db in
            try mason.record.insert(db)
            return try EntityHandleRecord.assign(.nonPlayerCharacter, recordId: mason.id, storyId: scene.story.id, in: db)
        }
        #expect(masonHandle.description == "npc_2")
    }

    @Test func parsesOnlyWellFormedHandles() {
        #expect(EntityHandle("npc_7") == EntityHandle(kind: .nonPlayerCharacter, number: 7))
        #expect(EntityHandle("loc_3")?.kind == .location)
        #expect(EntityHandle("quest_12")?.description == "quest_12")
        for invalid in ["", "npc", "npc_", "_7", "npc_0", "npc_07", "npc_-1", "npc_+1", "npc_7_1", "NPC_7", "dragon_1", "npc_٣", " npc_7"] {
            #expect(EntityHandle(invalid) == nil, "\(invalid) parsed")
        }
    }

    @Test func aliasesNeedOneOwnerAndMatchNormalized() async throws {
        let database = try await DBManager(path: ":memory:")
        let scene = Tavern()
        try await scene.save(in: database)
        let repository = RecordRepository<EntityAliasRecord>(database: database)
        let keeper = EntityAliasModel(storyId: scene.story.id, nonPlayerCharacterId: scene.guardNPC.id, alias: "The  Kéeper")
        try await repository.save(keeper.record)
        #expect(try await repository.get(id: keeper.id)?.normalizedAlias == "the keeper")
        #expect(EntityAliasRecord.normalize(" THE keeper ") == "the keeper")

        let duplicate = EntityAliasModel(storyId: scene.story.id, nonPlayerCharacterId: scene.guardNPC.id, alias: "the keeper")
        await #expect(throws: DatabaseError.self) { try await repository.save(duplicate.record) }
        let twoOwners = EntityAliasModel(storyId: scene.story.id, nonPlayerCharacterId: scene.guardNPC.id, itemId: scene.dagger.id, alias: "blade")
        await #expect(throws: DatabaseError.self) { try await repository.save(twoOwners.record) }
        let noOwner = EntityAliasModel(storyId: scene.story.id, alias: "nobody")
        await #expect(throws: DatabaseError.self) { try await repository.save(noOwner.record) }
        let blank = EntityAliasModel(storyId: scene.story.id, itemId: scene.dagger.id, alias: "   ")
        await #expect(throws: DatabaseError.self) { try await repository.save(blank.record) }

        // Another entity may share an alias; the engine's collision check finds both.
        let sameAliasForTable = EntityAliasModel(storyId: scene.story.id, worldObjectId: scene.table.id, alias: "the keeper")
        try await repository.save(sameAliasForTable.record)
        let matches = try await database.read { db in
            try EntityAliasRecord
                .filter(Column("storyId") == scene.story.id.uuidString)
                .filter(Column("normalizedAlias") == EntityAliasRecord.normalize("THE KEEPER"))
                .fetchCount(db)
        }
        #expect(matches == 2)
        try await RecordRepository<NonPlayerCharacterRecord>(database: database).delete(id: scene.guardNPC.id)
        #expect(try await repository.get(id: keeper.id) == nil)
    }

    @Test func turnsActionsAndEventsEnforceTheirLifecycle() async throws {
        let database = try await DBManager(path: ":memory:")
        let scene = Tavern()
        try await scene.save(in: database)
        let storyId = scene.story.id
        let playerMessage = StoryMessageModel(storyId: storyId, actor: .user, text: "I grab the dagger.")
        let turn = TurnModel(storyId: storyId, number: 1, playerMessageId: playerMessage.id)
        let action = TurnActionModel(storyId: storyId, turnId: turn.id, stepIndex: 0, providerCallId: "call_1", toolName: "manage_inventory", arguments: #"{"verb":"take","itemId":"item_1"}"#)
        try await database.write { db in
            try playerMessage.record.insert(db)
            try turn.record.insert(db)
            try action.record.insert(db)
        }

        let invalidWrites: [(String, @Sendable (Database) throws -> Void)] = [
            ("second running turn", { db in try TurnModel(storyId: storyId, number: 2).record.insert(db) }),
            ("duplicate turn number", { db in try TurnModel(storyId: storyId, number: 1, status: .closed).record.insert(db) }),
            ("duplicate step", { db in try TurnActionModel(storyId: storyId, turnId: turn.id, stepIndex: 0, toolName: "explore").record.insert(db) }),
            ("pending with result", { db in try TurnActionModel(storyId: storyId, turnId: turn.id, stepIndex: 1, toolName: "explore", result: "{}").record.insert(db) }),
            ("applied without result", { db in try TurnActionModel(storyId: storyId, turnId: turn.id, stepIndex: 1, toolName: "explore", status: .applied).record.insert(db) }),
            ("arguments not an object", { db in try TurnActionModel(storyId: storyId, turnId: turn.id, stepIndex: 1, toolName: "explore", arguments: "[]").record.insert(db) }),
            ("blank tool name", { db in try TurnActionModel(storyId: storyId, turnId: turn.id, stepIndex: 1, toolName: " ").record.insert(db) }),
            ("event sequence zero", { db in try GameEventModel(storyId: storyId, sequence: 0, type: "item_taken").record.insert(db) })
        ]
        for (name, write) in invalidWrites {
            await #expect(throws: DatabaseError.self, "\(name)") { try await database.write(write) }
        }

        // Complete the slot with its event in one transaction, as the engine will.
        let event = GameEventModel(storyId: storyId, turnId: turn.id, turnActionId: action.id, sequence: 1, type: "item_taken", payload: #"{"itemId":"item_1"}"#)
        try await database.write { db in
            var completed = action
            completed.status = .resolvedFailure
            completed.result = #"{"status":"resolved_failure"}"#
            try completed.record.update(db)
            try event.record.insert(db)
            try db.execute(sql: "UPDATE story SET revision = revision + 1 WHERE id = ?", arguments: [storyId.uuidString])
        }
        try await database.read { (db: Database) throws -> Void in
            #expect(try String.fetchOne(db, sql: "SELECT status FROM turn_action") == "resolved_failure")
            let storedAction = try #require(try TurnActionRecord.fetchOne(db))
            #expect(try storedAction.request(for: TurnActionRecord.events).fetchAll(db).map(\.id) == [event.id])
        }
        await #expect(throws: DatabaseError.self) {
            try await database.write { db in try GameEventModel(storyId: storyId, sequence: 1, type: "duplicate").record.insert(db) }
        }

        // Saving a stale story model keeps the engine's counters.
        try await StoryRepository(database: database).save(scene.story)
        #expect(try await StoryRepository(database: database).get(id: storyId)?.revision == 1)

        // Closing frees the story for its next turn; failed and interrupted messages are allowed.
        let bot = StoryMessageModel(storyId: storyId, actor: .bot, status: .interrupted, position: 1)
        try await database.write { db in
            try bot.record.insert(db)
            var closed = turn
            closed.status = .closed
            closed.botMessageId = bot.id
            closed.closedAt = .now
            try closed.record.update(db)
            try TurnModel(storyId: storyId, number: 2).record.insert(db)
        }
        #expect(try await RecordRepository<StoryMessageRecord>(database: database).get(id: bot.id)?.status == .interrupted)

        // Deleting a turn deletes its actions and keeps its events.
        try await RecordRepository<TurnRecord>(database: database).delete(id: turn.id)
        #expect(try await RecordRepository<TurnActionRecord>(database: database).getAll().isEmpty)
        let keptEvent = try #require(try await RecordRepository<GameEventRecord>(database: database).get(id: event.id))
        #expect(keptEvent.turnId == nil && keptEvent.turnActionId == nil)
    }

    @Test func encountersAllowOneActivePerStoryAndOneSeatPerCharacter() async throws {
        let database = try await DBManager(path: ":memory:")
        let scene = Tavern()
        try await scene.save(in: database)
        let storyId = scene.story.id
        let encounter = EncounterModel(storyId: storyId, locationId: scene.tavern.id)
        try await database.write { db in
            try encounter.record.insert(db)
            try EncounterParticipantModel(storyId: storyId, encounterId: encounter.id, playerCharacterId: scene.player.id, side: .ally, initiative: 14, turnPosition: 0).record.insert(db)
            try EncounterParticipantModel(storyId: storyId, encounterId: encounter.id, nonPlayerCharacterId: scene.guardNPC.id, side: .enemy, initiative: 9, turnPosition: 1).record.insert(db)
        }

        let invalidWrites: [(String, @Sendable (Database) throws -> Void)] = [
            ("second active encounter", { db in try EncounterModel(storyId: storyId).record.insert(db) }),
            ("character joins twice", { db in
                try EncounterParticipantModel(storyId: storyId, encounterId: encounter.id, playerCharacterId: scene.player.id, side: .ally, turnPosition: 2).record.insert(db)
            }),
            ("shared turn position", { db in
                let npc = NonPlayerCharacterModel(storyId: storyId, name: "Second guard")
                try npc.record.insert(db)
                try EncounterParticipantModel(storyId: storyId, encounterId: encounter.id, nonPlayerCharacterId: npc.id, side: .enemy, turnPosition: 1).record.insert(db)
            }),
            ("two characters in one seat", { db in
                try EncounterParticipantModel(storyId: storyId, encounterId: encounter.id, playerCharacterId: scene.player.id, nonPlayerCharacterId: scene.guardNPC.id, side: .enemy, turnPosition: 3).record.insert(db)
            }),
            ("round zero", { db in try db.execute(sql: "UPDATE encounter SET round = 0") })
        ]
        for (name, write) in invalidWrites {
            await #expect(throws: DatabaseError.self, "\(name)") { try await database.write(write) }
        }

        try await database.write { db in
            try db.execute(sql: "UPDATE encounter SET status = 'resolved'")
            try EncounterModel(storyId: storyId).record.insert(db)
        }
        try await RecordRepository<EncounterRecord>(database: database).delete(id: encounter.id)
        #expect(try await RecordRepository<EncounterParticipantRecord>(database: database).getAll().isEmpty)
    }
}

struct EnumOrderingTests {
    @Test func rarityAndDispositionAreOrdered() {
        #expect(ItemRarity.common < .legendary)
        #expect(ItemRarity.allCases.sorted() == ItemRarity.allCases)
        #expect(NPCDisposition.hostile < .neutral && NPCDisposition.friendly < .allied)
    }
}
