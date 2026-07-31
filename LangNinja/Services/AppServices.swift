import Observation

@Observable
@MainActor
final class AppServices {
    let translationService: any TranslationService
    let translationMode: TranslationServiceMode
    let imageTextRecognitionService: any ImageTextRecognitionService
    let videoTranscriptionService: any VideoTranscriptionService
    let speechModelManager = SpeechModelManager()

    init(
        translationService: any TranslationService,
        translationMode: TranslationServiceMode,
        imageTextRecognitionService: any ImageTextRecognitionService = VisionImageTextRecognitionService(),
        videoTranscriptionService: any VideoTranscriptionService = NativeVideoTranscriptionService()
    ) {
        self.translationService = translationService
        self.translationMode = translationMode
        self.imageTextRecognitionService = imageTextRecognitionService
        self.videoTranscriptionService = videoTranscriptionService
    }
}
