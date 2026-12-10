import Foundation

/// Whether an NPC, item, or world object survives scene cleanup. Ambient props have no row.
nonisolated enum EntityLifecycle: String, Codable, Hashable, Sendable, CaseIterable {
    /// May be deleted when the player leaves, if no event references it.
    case tracked
    /// Kept for the life of the story. Death and disappearance are state, never deletion.
    case persistent
}

/// Who created an NPC, item, or world object.
nonisolated enum EntityOrigin: String, Codable, Hashable, Sendable, CaseIterable {
    /// Story content created at story setup.
    case authored
    /// Materialized during play through `introduce_entity`.
    case introduced
}
