import Foundation

/// An NPC's attitude toward the player, ordered from most hostile to most supportive.
nonisolated enum NPCDisposition: String, Codable, Hashable, Sendable, CaseIterable, Comparable {
    case hostile
    case unfriendly
    case neutral
    case friendly
    case allied

    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    static func < (lhs: NPCDisposition, rhs: NPCDisposition) -> Bool {
        lhs.rank < rhs.rank
    }
}

nonisolated struct NonPlayerCharacterModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var name: String
    var description: String = ""
    var role: String = ""
    var disposition: NPCDisposition = .neutral
    var attributes: [String: Int] = [:]
    var isAlive: Bool = true
    var health: Int = 100
    var maxHealth: Int = 100
    var isMerchant: Bool = false
    var priceModifier: Double = 1
    var locationId: UUID? = nil
    var image: Data? = nil
    var lifecycle: EntityLifecycle = .tracked
    var origin: EntityOrigin = .authored
}

extension NonPlayerCharacterModel {
    nonisolated init(record: NonPlayerCharacterRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.name = record.name
        self.description = record.description
        self.role = record.role
        self.disposition = record.disposition
        self.attributes = record.attributes
        self.isAlive = record.isAlive
        self.health = record.health
        self.maxHealth = record.maxHealth
        self.isMerchant = record.isMerchant
        self.priceModifier = record.priceModifier
        self.locationId = record.locationId
        self.image = record.image
        self.lifecycle = record.lifecycle
        self.origin = record.origin
    }

    nonisolated var record: NonPlayerCharacterRecord {
        NonPlayerCharacterRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            name: name,
            description: description,
            role: role,
            disposition: disposition,
            attributes: attributes,
            isAlive: isAlive,
            health: health,
            maxHealth: maxHealth,
            isMerchant: isMerchant,
            priceModifier: priceModifier,
            locationId: locationId,
            image: image,
            lifecycle: lifecycle,
            origin: origin
        )
    }
}
