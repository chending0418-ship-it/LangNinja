import Observation

@Observable
@MainActor
final class AppServices {
    let translationService: any TranslationService
    let translationMode: TranslationServiceMode
    let speechModelManager = SpeechModelManager()

    init(
        translationService: any TranslationService,
        translationMode: TranslationServiceMode
    ) {
        self.translationService = translationService
        self.translationMode = translationMode
    }
}
