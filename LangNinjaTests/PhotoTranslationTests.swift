import Foundation
import Testing
import UIKit
@testable import LangNinja

struct PhotoTranslationTests {
    @Test
    func combinesOnlySelectedTextBlocksInReadingOrder() {
        let first = RecognizedTextBlock(text: "第一行", confidence: 0.98)
        let second = RecognizedTextBlock(text: "第二行", confidence: 0.92)
        let third = RecognizedTextBlock(text: "第三行", confidence: 0.86)

        let combined = RecognizedTextSelection.combinedText(
            from: [first, second, third],
            selectedIDs: [first.id, third.id]
        )

        #expect(combined == "第一行\n第三行")
    }

    @Test
    func extractsAndDeduplicatesDomainTermsForVision() {
        let words = VisionImageTextRecognitionService.customWords(
            from: [
                "walk-off＝再见安打",
                "送りバント = 牺牲触击",
                "walk-off＝重复内容",
                "A"
            ]
        )

        #expect(words.contains("walk-off"))
        #expect(words.contains("再见安打"))
        #expect(words.contains("送りバント"))
        #expect(words.filter { $0 == "walk-off" }.count == 1)
        #expect(!words.contains("A"))
    }

    @Test
    func photoInputKindPersistsAndLegacyRecordsDefaultToText() {
        let photoSegment = makeSegment(inputKind: .photo)
        #expect(photoSegment.inputKind == .photo)

        photoSegment.inputKindRawValue = nil
        #expect(photoSegment.inputKind == .text)
    }

    @Test
    func rejectsInvalidImageData() {
        #expect(throws: PhotoInputError.self) {
            try PhotoMediaPreparer.prepare(imageData: Data("not an image".utf8))
        }
    }

    @Test
    @MainActor
    func preparesAndRecognizesGeneratedSupportedLanguagePhotos() async throws {
        let fixtures = [
            (languageCode: "en", sourceText: "LANGNINJA", expectedText: "LANGNINJA"),
            (languageCode: "zh-Hans", sourceText: "你好世界", expectedText: "你好"),
            (languageCode: "ja", sourceText: "こんにちは", expectedText: "こんにちは"),
            (languageCode: "ko", sourceText: "안녕하세요", expectedText: "안녕하세요")
        ]

        for fixture in fixtures {
            let imageData = try makeImageData(text: fixture.sourceText)
            let preparedPhoto = try PhotoMediaPreparer.prepare(imageData: imageData)
            let blocks = try await VisionImageTextRecognitionService().recognize(
                imageData: preparedPhoto.imageData,
                language: AppLanguage.language(for: fixture.languageCode),
                contextualStrings: []
            )

            let recognizedText = blocks.map(\.text).joined(separator: " ")
            #expect(
                recognizedText.localizedCaseInsensitiveContains(fixture.expectedText),
                "\(fixture.languageCode) OCR result was: \(recognizedText)"
            )
        }
    }

    @MainActor
    private func makeImageData(text: String) throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1_600, height: 500))
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1_600, height: 500))

            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 180, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            NSString(string: text).draw(
                at: CGPoint(x: 120, y: 140),
                withAttributes: attributes
            )
        }

        return try #require(image.pngData())
    }

    private func makeSegment(inputKind: TranslationInputKind) -> TranslationSegment {
        TranslationSegment(
            speaker: .me,
            sourceLanguageCode: "en",
            targetLanguageCode: "zh-Hans",
            sourceText: "Walk-off single",
            translatedText: "再见安打",
            isDemoTranslation: false,
            inputKind: inputKind
        )
    }
}
