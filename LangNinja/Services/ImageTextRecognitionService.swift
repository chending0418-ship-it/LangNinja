import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

struct PreparedPhoto: Identifiable, Sendable {
    let id: UUID
    let imageData: Data

    init(id: UUID = UUID(), imageData: Data) {
        self.id = id
        self.imageData = imageData
    }
}

struct RecognizedTextBlock: Identifiable, Equatable, Sendable {
    let id: UUID
    let text: String
    let confidence: Float

    init(id: UUID = UUID(), text: String, confidence: Float) {
        self.id = id
        self.text = text
        self.confidence = confidence
    }
}

enum RecognizedTextSelection {
    static func combinedText(
        from blocks: [RecognizedTextBlock],
        selectedIDs: Set<UUID>
    ) -> String {
        blocks
            .filter { selectedIDs.contains($0.id) }
            .map(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

protocol ImageTextRecognitionService: Sendable {
    func recognize(
        imageData: Data,
        language: AppLanguage,
        contextualStrings: [String]
    ) async throws -> [RecognizedTextBlock]
}

struct VisionImageTextRecognitionService: ImageTextRecognitionService {
    func recognize(
        imageData: Data,
        language: AppLanguage,
        contextualStrings: [String]
    ) async throws -> [RecognizedTextBlock] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = false
        request.usesLanguageCorrection = true
        request.recognitionLanguages = [Locale.Language(identifier: language.localeIdentifier)]
        request.customWords = Self.customWords(from: contextualStrings)

        let observations = try await request.perform(on: imageData)

        return observations
            .filter { !$0.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { left, right in
                let leftRect = left.boundingBox.cgRect
                let rightRect = right.boundingBox.cgRect
                let verticalDifference = abs(leftRect.maxY - rightRect.maxY)

                if verticalDifference > 0.025 {
                    return leftRect.maxY > rightRect.maxY
                }
                return leftRect.minX < rightRect.minX
            }
            .map {
                RecognizedTextBlock(
                    text: $0.transcript.trimmingCharacters(in: .whitespacesAndNewlines),
                    confidence: $0.confidence
                )
            }
    }

    static func customWords(from contextualStrings: [String]) -> [String] {
        var seen = Set<String>()
        var words: [String] = []

        for entry in contextualStrings {
            let candidates = entry.split { character in
                character == "＝" || character == "=" || character == "→"
            }

            for candidate in candidates {
                let word = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                guard word.count >= 2, seen.insert(word).inserted else { continue }
                words.append(word)
                if words.count == 200 {
                    return words
                }
            }
        }

        return words
    }
}

enum PhotoMediaPreparer {
    static func prepare(imageData: Data, maximumPixelSize: Int = 4_096) throws -> PreparedPhoto {
        guard !imageData.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
            throw PhotoInputError.invalidImage
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw PhotoInputError.invalidImage
        }

        let destinationData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            destinationData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw PhotoInputError.cannotPrepareImage
        }

        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.92
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw PhotoInputError.cannotPrepareImage
        }

        return PreparedPhoto(imageData: destinationData as Data)
    }
}

enum PhotoInputError: LocalizedError {
    case invalidImage
    case cannotPrepareImage
    case cannotLoadSelection
    case noTextFound
    case cameraUnavailable
    case cameraPermissionDenied

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            "无法读取这张照片，请选择其他图片。"
        case .cannotPrepareImage:
            "照片处理失败，请稍后重试。"
        case .cannotLoadSelection:
            "无法从照片库载入所选图片，请确认 iCloud 下载完成后重试。"
        case .noTextFound:
            "没有识别到可翻译的文字。请换一张更清晰的照片，或直接输入文字。"
        case .cameraUnavailable:
            "当前设备无法使用相机。你仍可以从照片中选择图片。"
        case .cameraPermissionDenied:
            "相机权限未开启。请在系统设置中允许 LangNinja 使用相机，或从照片中选择图片。"
        }
    }
}
