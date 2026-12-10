import Foundation

nonisolated struct StoryModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var title: String
    var description: String = ""
    var tags: [String] = []
    var image: Data? = nil
    /// Written only by the engine. `StoryRepository.save` keeps the stored value.
    var revision: Int = 0
    /// Written only by the engine. `StoryRepository.save` keeps the stored value.
    var turnCount: Int = 0
    var storyMessages: [StoryMessageModel] = []
}

extension StoryModel {
    nonisolated init(record: StoryRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.title = record.title
        self.description = record.description
        self.tags = record.tags
        self.image = record.image
        self.revision = record.revision
        self.turnCount = record.turnCount
    }

    nonisolated var record: StoryRecord {
        StoryRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            title: title,
            description: description,
            tags: tags,
            image: image,
            revision: revision,
            turnCount: turnCount
        )
    }
}
