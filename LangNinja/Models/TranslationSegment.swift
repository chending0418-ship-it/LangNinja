import Foundation
import SwiftData

@Model
final class TranslationSegment {
    @Attribute(.unique) var id: UUID
    var speakerRawValue: String
    var sourceLanguageCode: String
    var targetLanguageCode: String
    var sourceText: String
    var translatedText: String
    var createdAt: Date
    var isDemoTranslation: Bool

    init(
        id: UUID = UUID(),
        speaker: TranslationSpeaker,
        sourceLanguageCode: String,
        targetLanguageCode: String,
        sourceText: String,
        translatedText: String,
        createdAt: Date = .now,
        isDemoTranslation: Bool
    ) {
        self.id = id
        self.speakerRawValue = speaker.rawValue
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguageCode = targetLanguageCode
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.createdAt = createdAt
        self.isDemoTranslation = isDemoTranslation
    }

    var speaker: TranslationSpeaker {
        TranslationSpeaker(rawValue: speakerRawValue) ?? .me
    }
}

enum TranslationSpeaker: String, Sendable {
    case me
    case other

    var displayName: String {
        switch self {
        case .me: "我"
        case .other: "对方"
        }
    }
}
