import Foundation
import SwiftData

@Model
final class DomainProfile {
    @Attribute(.unique) var id: UUID
    var name: String
    var summary: String
    var systemImage: String
    var expertInstruction: String
    var terminologyText: String
    var isBuiltIn: Bool
    var sortOrder: Int
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        summary: String,
        systemImage: String,
        expertInstruction: String,
        terminology: [String] = [],
        isBuiltIn: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.systemImage = systemImage
        self.expertInstruction = expertInstruction
        self.terminologyText = terminology.joined(separator: "\n")
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    var terminology: [String] {
        terminologyText
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }
    }
}
