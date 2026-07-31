import Foundation
import SwiftData

@Model
final class TranslationSession {
    @Attribute(.unique) var id: UUID
    var title: String
    var myLanguageCode: String
    var otherLanguageCode: String
    var domainName: String
    var domainSummary: String
    var domainSystemImage: String
    var domainExpertInstruction: String
    var domainTerminologyText: String
    var createdAt: Date
    var updatedAt: Date
    var archivedAt: Date?

    @Relationship(deleteRule: .cascade)
    var segments: [TranslationSegment]

    init(
        id: UUID = UUID(),
        title: String,
        myLanguageCode: String,
        otherLanguageCode: String,
        domain: DomainProfile,
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.myLanguageCode = myLanguageCode
        self.otherLanguageCode = otherLanguageCode
        self.domainName = domain.name
        self.domainSummary = domain.summary
        self.domainSystemImage = domain.systemImage
        self.domainExpertInstruction = domain.expertInstruction
        self.domainTerminologyText = domain.terminologyText
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.archivedAt = nil
        self.segments = []
    }

    var myLanguage: AppLanguage {
        AppLanguage.language(for: myLanguageCode)
    }

    var otherLanguage: AppLanguage {
        AppLanguage.language(for: otherLanguageCode)
    }

    var domainTerminology: [String] {
        domainTerminologyText
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    var placeholderTitle: String {
        "\(myLanguage.shortName) ⇄ \(otherLanguage.shortName)"
    }

    var needsAutomaticTitle: Bool {
        title == placeholderTitle || title == "新会话"
    }

    func applyAutomaticTitle(_ suggestedTitle: String?) {
        guard needsAutomaticTitle else { return }
        let cleanTitle = suggestedTitle?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cleanTitle, !cleanTitle.isEmpty else { return }
        title = cleanTitle
    }
}
