import Foundation

/// What a world object is, which decides the interactions the engine allows on it.
nonisolated enum WorldObjectKind: String, Codable, Hashable, Sendable, CaseIterable {
    /// Opens and closes; may be locked. A door gating an exit.
    case door
    /// Holds items inside, such as a chest or barrel. May be opened, closed, and locked.
    case container
    /// Holds items on top, such as a table or shelf.
    case surface
    /// Can be activated, such as a lever or switch.
    case mechanism
    /// Scenery the player can examine or search, such as a statue or well.
    case feature
}

/// A world object's current condition. Whether it is locked is the separate `isLocked` flag.
nonisolated enum WorldObjectState: String, Codable, Hashable, Sendable, CaseIterable {
    /// No special condition, such as a table or a statue.
    case normal
    /// A door or container that is open.
    case open
    /// A door or container that is shut.
    case closed
    /// A mechanism that is switched on or triggered.
    case active
    /// A mechanism that is switched off or at rest.
    case inactive
    /// Destroyed or forced; it no longer opens, closes, or activates.
    case broken
}

nonisolated struct WorldObjectModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var locationId: UUID
    var name: String
    var description: String = ""
    var kind: WorldObjectKind = .feature
    var state: WorldObjectState = .normal
    var isLocked: Bool = false
    var keyItemId: UUID? = nil
    var isHidden: Bool = false
    var template: String = ""
    var lifecycle: EntityLifecycle = .tracked
    var origin: EntityOrigin = .authored
}

extension WorldObjectModel {
    nonisolated init(record: WorldObjectRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.locationId = record.locationId
        self.name = record.name
        self.description = record.description
        self.kind = record.kind
        self.state = record.state
        self.isLocked = record.isLocked
        self.keyItemId = record.keyItemId
        self.isHidden = record.isHidden
        self.template = record.template
        self.lifecycle = record.lifecycle
        self.origin = record.origin
    }

    nonisolated var record: WorldObjectRecord {
        WorldObjectRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            locationId: locationId,
            name: name,
            description: description,
            kind: kind,
            state: state,
            isLocked: isLocked,
            keyItemId: keyItemId,
            isHidden: isHidden,
            template: template,
            lifecycle: lifecycle,
            origin: origin
        )
    }
}
