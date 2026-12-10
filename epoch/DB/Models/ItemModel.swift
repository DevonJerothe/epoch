import Foundation

nonisolated enum ItemCategory: String, Codable, Hashable, Sendable, CaseIterable {
    case weapon
    case armor
    case accessory
    case consumable
    case tool
    case key
    case treasure
    case material
    case quest
    case miscellaneous
}

/// Ordered from least to most powerful, so template ceilings can compare rarities.
nonisolated enum ItemRarity: String, Codable, Hashable, Sendable, CaseIterable, Comparable {
    case common
    case uncommon
    case rare
    case epic
    case legendary

    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    static func < (lhs: ItemRarity, rhs: ItemRarity) -> Bool {
        lhs.rank < rhs.rank
    }
}

nonisolated struct ItemModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var name: String
    var description: String = ""
    var category: ItemCategory = .miscellaneous
    var rarity: ItemRarity = .common
    var value: Int = 0
    var weight: Double = 0
    var isConsumable: Bool = false
    var effects: [String: Int] = [:]
    var image: Data? = nil
    var lifecycle: EntityLifecycle = .tracked
    var origin: EntityOrigin = .authored
}

extension ItemModel {
    nonisolated init(record: ItemRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.name = record.name
        self.description = record.description
        self.category = record.category
        self.rarity = record.rarity
        self.value = record.value
        self.weight = record.weight
        self.isConsumable = record.isConsumable
        self.effects = record.effects
        self.image = record.image
        self.lifecycle = record.lifecycle
        self.origin = record.origin
    }

    nonisolated var record: ItemRecord {
        ItemRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            name: name,
            description: description,
            category: category,
            rarity: rarity,
            value: value,
            weight: weight,
            isConsumable: isConsumable,
            effects: effects,
            image: image,
            lifecycle: lifecycle,
            origin: origin
        )
    }
}
