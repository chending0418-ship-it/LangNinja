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
    var inputKindRawValue: String?
    var mediaStartTimeSeconds: Double?
    var mediaEndTimeSeconds: Double?

    init(
        id: UUID = UUID(),
        speaker: TranslationSpeaker,
        sourceLanguageCode: String,
        targetLanguageCode: String,
        sourceText: String,
        translatedText: String,
        createdAt: Date = .now,
        isDemoTranslation: Bool,
        inputKind: TranslationInputKind = .text,
        mediaStartTimeSeconds: Double? = nil,
        mediaEndTimeSeconds: Double? = nil
    ) {
        self.id = id
        self.speakerRawValue = speaker.rawValue
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguageCode = targetLanguageCode
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.createdAt = createdAt
        self.isDemoTranslation = isDemoTranslation
        self.inputKindRawValue = inputKind.rawValue
        self.mediaStartTimeSeconds = mediaStartTimeSeconds
        self.mediaEndTimeSeconds = mediaEndTimeSeconds
    }

    var speaker: TranslationSpeaker {
        TranslationSpeaker(rawValue: speakerRawValue) ?? .me
    }

    var inputKind: TranslationInputKind {
        TranslationInputKind(rawValue: inputKindRawValue ?? "") ?? .text
    }

    var mediaTimeRangeText: String? {
        guard let start = mediaStartTimeSeconds,
              let end = mediaEndTimeSeconds else {
            return nil
        }
        return "\(VideoTimeFormatter.string(from: start))–\(VideoTimeFormatter.string(from: end))"
    }
}

enum TranslationInputKind: String, Sendable {
    case text
    case speech
    case photo
    case videoAudio

    var displayName: String {
        switch self {
        case .text: "文字"
        case .speech: "语音"
        case .photo: "照片"
        case .videoAudio: "视频音频"
        }
    }

    var systemImage: String {
        switch self {
        case .text: "keyboard"
        case .speech: "waveform"
        case .photo: "photo"
        case .videoAudio: "video"
        }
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
