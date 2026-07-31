import Observation

@Observable
@MainActor
final class AppServices {
    let translationService: any TranslationService
    let translationMode: TranslationServiceMode

    init(
        translationService: any TranslationService,
        translationMode: TranslationServiceMode
    ) {
        self.translationService = translationService
        self.translationMode = translationMode
    }
}
