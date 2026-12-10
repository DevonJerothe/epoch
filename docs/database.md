# Epoch database

Epoch stores its local story worlds in `Documents/epoch.sqlite` using GRDB 7.11.1, a serialized `DatabaseQueue`, foreign-key enforcement, and WAL journaling. Repository failures propagate to their caller. `try await DBManager(path: ":memory:")` creates an isolated, already-started database for tests and previews.

`DatabaseMigrations` registers two migrations, calling record-owned declarative migration functions in dependency order. Table columns, constraints, relationships, and indexes are defined alongside their record. GRDB also maintains its own migration bookkeeping table.

- `v1_story_world` creates the story world: stories, messages, characters, items, inventory, locations, quests, lore, actions, and status effects. Each record's `migrateTable` holds its v1 definition.
- `v2_turn_orchestration` adds what the turn engine needs ([turn-orchestration-plan.md](turn-orchestration-plan.md) §3, §6, §7): world objects, exits, aliases, handles, encounters, and turn/action/event storage, plus new columns on existing tables. New tables use `migrateTable`. Changed tables use `migrateV2`: `story` adds columns with `ALTER TABLE`, and a table whose `CHECK` constraints change (`item`, `non_player_character`, `player_inventory`, `story_message`) is rebuilt by copying its rows into a new table, so IDs, data, and references to it are kept. Free-text v1 categories, rarities, and dispositions are matched to the new enums ignoring case and surrounding spaces; any other value becomes the default. The migration also assigns handles to existing players, NPCs, items, locations, and quests.

During development, builds use fresh databases; v1 does not upgrade earlier development schemas. Add new named migrations for future schema changes; do not edit a migration once released, including a record's `migrateTable` or `migrateV2` body. GRDB runs each migration with foreign keys disabled and checks every foreign key before committing it.

## Startup lifecycle

`DBManager` is the `@MainActor`, observable owner of startup state; it does no database work when constructed. `AppDatabase` is the Sendable handle that privately owns the `DatabaseQueue`. Its `@concurrent` `open` functions create the documents directory, open and configure the queue, and run migrations off the main actor.

`DBManager.state` is one of:

- `.loading`: the initial state and the state during an attempt. The app shows a progress indicator and `read`/`write` throw `AppDBError.unavailable`.
- `.ready`: the database is open and migrated. Database-dependent content is only shown in this state.
- `.failed(AppDBError)`: the error has been reported to `ErrorManager` and the app shows a retry screen. `read`/`write` throw the startup error.

`await DBManager.shared.start()` runs startup; the app root calls it from `.task`, and the retry button calls it again. It returns immediately once ready, and overlapping calls join the attempt in flight, so the database is never opened twice. The attempt is not cancelled when a calling view goes away. Tests inject `DBManager(open:)` to delay or fail startup.

## Tables

All records have a UUID primary key and `createdAt`/`updatedAt` dates. UUIDs, including foreign keys, are encoded as uppercase text. Every RPG record and message belongs to a story. Composite foreign keys enforce that linked records belong to the same story, including when existing records are updated.

| Table | Stored data and relationships |
| --- | --- |
### Story world

| Table | Stored data and relationships |
| --- | --- |
| `story` | Title, description, tags, image, `revision`, `turnCount`; owns the story world and message history. |
| `story_message` | Story, actor, generation status, text, image, token count, ordering position; owns actions. |
| `player_character` | Story, name, description, class, level, experience, current/max health, currency, attributes, image, optional current location. A story can contain multiple players. |
| `player_inventory` | Story, exactly one holder (player, NPC, location, or container object), item, positive quantity, optional equipment slot. One stack per holder/item pair. Only players and NPCs can equip; equipped entries contain one item, with one equipped entry per slot per owner. The model/record/table names remain valid for every holder type. |
| `item` | Story, name, description, category (enum), rarity (enum), value, weight, consumable flag, effects, image, lifecycle, origin. Each item is a story-local definition; inventory tracks ownership and quantity. |
| `non_player_character` | Story, name, description, role, disposition (enum), attributes, alive flag, current/max health, merchant flag, price modifier, image, optional location, lifecycle, origin; has inventory and status-effect associations. A merchant's stock is its inventory. |
| `status_effect` | Story, exactly one player or NPC owner, name, description, numeric modifiers, custom effects, removal conditions, optional remaining turns. Both character records expose a `statusEffects` association. |
| `location` | Story, name, description, discovered flag, image, optional parent location for regions/buildings/rooms. A location cannot directly parent itself. |
| `location_exit` | Story, from location, to location, name, description, locked and hidden flags. Exits are one-way; a two-way passage is two rows. Exit names are unique per origin location, and an exit cannot lead to its own origin. |
| `world_object` | Story, location, name, description, kind (enum), state (enum), locked and hidden flags, optional key item, template key, lifecycle, origin. Doors, chests, tables, and levers. An object holds items through `player_inventory.containerObjectId`. |
| `entity_alias` | Story, exactly one NPC, item, world object, or location, display alias, normalized alias. A normalized alias is unique per entity, and indexed per story for name-collision checks. |
| `quest` | Story, title, description, status, objectives, experience/currency rewards, completion date; optional giver NPC, location, and assigned player. |
| `lore_item` | Story, title, text, category, keywords, discovered flag; optional location, NPC, and item links. |
| `story_message_action` | Story, owning message, title, text, kind, status, ordering position, resolution date; optional location, NPC, item, and quest targets. Position is unique within a message. |

### Turn engine

| Table | Stored data and relationships |
| --- | --- |
| `entity_handle` | Story, kind, number, record ID. Maps a model-facing handle such as `npc_7` to a record. See [Entity handles](#entity-handles). |
| `encounter` | Story, optional location, status (`active`, `resolved`), round, and the turn position of the participant whose turn it is. At most one active encounter per story. |
| `encounter_participant` | Story, encounter, exactly one player or NPC, side (`ally`, `enemy`, `neutral`), status (`active`, `fled`, `defeated`), initiative, and turn position. A character joins an encounter once, and turn positions are unique per encounter. |
| `turn` | Story, turn number, optional player and bot messages, status (`running`, `closed`, `failed`), step count, close date. Turn numbers are unique per story, and at most one turn per story is `running`. |
| `turn_action` | Story, turn, step index, optional provider call ID, tool name, canonical arguments JSON, status, optional result code, result JSON. One slot per dispatched tool call, unique on turn and step index. |
| `game_event` | Story, optional turn and action, sequence, type, payload JSON, visibility (`player`, `hidden`). The record of what happened, including rolls and scored difficulty. Sequence is unique per story. |

Tags, keywords, character attributes, item effects, and quest objectives are Codable JSON columns. Arrays and dictionaries are validated as JSON of the expected shape by SQLite. Quest objectives are embedded values with stable IDs, descriptions, progress, and targets. Character classes and attribute keys stay flexible for different RPG settings. Message actors/statuses, quest statuses, action kinds/statuses, item categories and rarities, NPC dispositions, world-object kinds and states, and every v2 status, side, lifecycle, origin, and visibility value use explicit enums with database checks. A world object's `template` is a free-text key into the ruleset's templates.

| Enum | Values | Default |
| --- | --- | --- |
| `ItemCategory` | `weapon`, `armor`, `accessory`, `consumable`, `tool`, `key`, `treasure`, `material`, `quest`, `miscellaneous` | `miscellaneous` |
| `ItemRarity` | `common`, `uncommon`, `rare`, `epic`, `legendary` (ordered, `Comparable`) | `common` |
| `NPCDisposition` | `hostile`, `unfriendly`, `neutral`, `friendly`, `allied` (ordered, `Comparable`) | `neutral` |
| `WorldObjectKind` | `door`, `container` (items inside), `surface` (items on top), `mechanism` (activated), `feature` (scenery) | `feature` |
| `WorldObjectState` | `normal`, `open`, `closed`, `active`, `inactive`, `broken`. Locking is the separate `isLocked` flag. | `normal` |

`MessageStatus` adds `failed` (generation did not complete) and `interrupted` (the app stopped mid-turn) to `loading`, `thinking`, `streaming`, and `done`.

### Entities, lifecycle, and representation

`lifecycle` is `tracked` or `persistent` and `origin` is `authored` or `introduced` on NPCs, items, and world objects; both default to `tracked` and `authored`. Ambient props have no row at all. `introduce_entity` creates `introduced` rows; the engine promotes them to `persistent`. Death and disappearance are state (`isAlive`, location), never deletion.

`story.revision` is incremented by the engine with every committed mutation and keys cached projections. `story.turnCount` is the last assigned turn number. `StoryRepository.save` never changes either: only the engine writes them.

Examples of what v2 can represent:

- **A dagger on a table.** A `surface` `world_object` "table" in the tavern, and a `player_inventory` row for the dagger item with `containerObjectId` set to the table. Taking it moves the row's holder to the player; the item ID does not change.
- **A guard with health.** A `non_player_character` with `health` 18 and `maxHealth` 20; `health` must stay between 0 and `maxHealth`.
- **An exit between two locations.** A `location_exit` from the tavern to the courtyard named "side door", and a second row back if the passage runs both ways.

### Entity handles

The model never sees UUIDs. `entity_handle` maps a story-scoped handle to a record. A handle is its kind's prefix and a number: `pc_1`, `npc_7`, `item_12`, `obj_4`, `loc_3`, `quest_2`. Numbers count up per story and kind, from 1.

- `EntityHandleRecord.assign(_:recordId:storyId:in:)` runs inside a write. It returns the record's existing handle, or creates the next one after checking that the record exists in that story's table for the kind.
- `resolve(_:storyId:in:)` returns the record ID, or `nil` for a handle that was never assigned in that story. `handle(for:kind:storyId:in:)` goes the other way.
- `EntityHandle(_:)` parses a handle string and rejects any other shape.

`(storyId, kind, number)` and `(storyId, kind, recordId)` are unique, so one record has one handle and a handle names one record. `recordId` points into several tables, so it has no foreign key: deleting an entity keeps its handle row. A handle therefore stays reserved for the story's life and is never reused; resolving it finds no record, which the tool adapter reports as `INVALID_TARGET`. Deleting a story deletes its handles.

### Turns, actions, and events

A turn ties the player's `story_message` and the bot's narration together without copying their text. The engine writes a `pending` `turn_action` before its transaction, then completes it with a status of `applied`, `resolved_failure`, `rejected`, or `skipped` and a result JSON in the same transaction as the state change and its events. A `pending` slot has no result, and a completed slot always has one. `game_event.turnActionId` links each event to its action, so an action's events are found by that column rather than a list stored on the action. `arguments`, `result`, and `payload` are JSON objects; their contents are defined by the engine's typed commands and results.

## Deletion and updates

- Deleting a story cascades through its world, messages, and actions.
- Deleting a player or NPC deletes its inventory entries and applied status effects. Deleting an item deletes its inventory entries.
- Deleting a message deletes its actions.
- Deleting an optional target (location, NPC, item, quest, or assigned player) clears that reference and preserves the referencing record.
- Deleting a location deletes its exits (both directions), its world objects, and the items held in it or in its objects. An encounter there keeps its row with no location.
- Deleting a world object deletes the items it holds. Deleting an item key clears `keyItemId` on objects.
- Deleting an NPC, item, world object, or location deletes its aliases. Deleting a player or NPC deletes its encounter participation. Deleting an encounter deletes its participants.
- Deleting a turn deletes its actions. Events keep their row and lose the turn or action link. Deleting a message clears it from its turn.
- Entity handles are deleted only with their story.
- Health, levels, rewards, currency, token counts, weights, ordering positions, inventory quantities, price modifiers, revisions, turn numbers, step indexes, event sequences, rounds, and turn positions have database constraints.
- Repositories refresh `updatedAt` when saving. Direct GRDB writes must maintain timestamps themselves.

Foreign-key indexes support relationship queries. Additional indexes support ordered messages/actions, quest status queries, and equipment-slot uniqueness. GRDB associations specify foreign keys explicitly because the schema has both individual and composite relationships.

## Access

Models are UI/domain values. Their `record` property converts to a database record, and `init(record:)` converts back. All models and records are Sendable; database conversions are nonisolated. Models use UUIDs for relationship IDs, replacing the initial message stub's empty string ID.

```swift
let story = StoryModel(title: "The Forgotten Kingdom")
let stories = StoryRepository()
try await stories.save(story)

let player = PlayerCharacterModel(storyId: story.id, name: "Ari")
let players = RecordRepository<PlayerCharacterRecord>()
let storedPlayer = try await players.save(player.record)
let loadedPlayer = PlayerCharacterModel(record: storedPlayer)

let inventory = try await DBManager.shared.read { db in
    try storedPlayer.request(for: PlayerCharacterRecord.inventory).fetchAll(db)
}
```

`DBManager.read`/`write` and every repository method are `async throws`: the caller suspends while the closure runs on the database queue through GRDB's async APIs, so main-actor callers never block on SQLite. Closures are `@Sendable` and must return Sendable values (models, records, counts); keep `Database`, `Row`, and cursors inside the closure. Repositories are nonisolated Sendable values usable from any actor; the no-argument initializer uses `DBManager.shared` and is main-actor only, so pass `database:` elsewhere. Catch errors at the app boundary, report them to `ErrorManager`, and assign results to UI state on the main actor.

Cancellation: GRDB's async `read`/`write` throw `CancellationError` when the calling task is cancelled, and a cancelled write rolls back. A save started from a view's `.task` is therefore dropped if the view disappears. Start saves that must complete from an unstructured task owned by a view model or manager, and do not report `CancellationError` to `ErrorManager` as an operational failure.

`AppDatabase.open` traps in debug and test builds if it is ever called on the main thread.

`RecordRepository<Record>` provides get-all, UUID lookup, save, and delete for every table. Use `DBManager.write` for operations that change several records together, such as transferring items or applying a quest reward; GRDB rolls back the transaction on failure.

`StoryRepository.getAll()` loads story summaries without messages. `get(id:)` loads a consistent snapshot of a story, its ordered messages, and each message's ordered actions. `save(_:)` atomically upserts the supplied story/messages/actions, validates their ownership, and preserves omitted children. Delete children explicitly through their typed repository. Set message/action positions when composing history and choices.

The schema stores game state; it does not execute combat, rewards, action effects, or discovery rules. Quest completion dates and objective progress are managed by game logic. No seed rows or invented campaign content are created.

## Status effects

An applied effect is a row in `status_effect`, rather than a shared definition. The same effect name can be applied independently to different characters, with different durations or modifiers. Exactly one owner must be present, and that owner must belong to the effect's story.

```swift
let soaked = StatusEffectModel(
    storyId: story.id,
    playerCharacterId: player.id,
    name: "Soaked",
    modifiers: [StatusEffectModifier(target: "attribute.stealth", operation: .add, value: -1)],
    removalConditions: ["drying_off"],
    turnsRemaining: 3
)
try await RecordRepository<StatusEffectRecord>().save(soaked.record)

let goldenFingers = StatusEffectModel(
    storyId: story.id,
    playerCharacterId: player.id,
    name: "Golden Fingers",
    modifiers: [StatusEffectModifier(target: "loot.container.gold", operation: .multiply, value: 1.1)]
)
```

`target` is a game-defined key; `.add` changes its value by the stated amount and `.multiply` uses a factor (1.1 means 10% more). `customEffects` stores named custom behavior descriptions; `removalConditions` stores event keys such as `drying_off`. Numeric modifiers and custom behaviors remain data for the game engine to interpret, without mutating base attributes when saving an effect.

`turnsRemaining == nil` lasts until explicitly removed; zero is expired (`StatusEffectModel.isActive == false`), and negative values are rejected. Game logic decrements durations, removes effects when a removal condition occurs, and filters expired effects when applying modifiers. Persistence does not automatically advance turns or execute effects.

Use either character record's `request(for: ...statusEffects)` or `request(for: ...inventory)` to fetch owned effects/items. NPCs have the same flexible attributes dictionary as players. Inventory ownership can be transferred by setting the old owner to nil and the new owner ID in a single save. Stack and equipment-slot uniqueness are enforced separately for player and NPC owners.
