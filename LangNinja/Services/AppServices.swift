import Observation

@Observable
@MainActor
final class AppServices {
    let translationService: any TranslationService
    let translationMode: TranslationServiceMode
    let imageTextRecognitionService: any ImageTextRecognitionService
    let speechModelManager = SpeechModelManager()

    init(
        translationService: any TranslationService,
        translationMode: TranslationServiceMode,
        imageTextRecognitionService: any ImageTextRecognitionService = VisionImageTextRecognitionService()
    ) {
        self.translationService = translationService
        self.translationMode = translationMode
        self.imageTextRecognitionService = imageTextRecognitionService
    }
}
