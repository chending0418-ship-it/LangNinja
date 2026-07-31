import SwiftData
import SwiftUI

@main
struct LangNinjaApp: App {
    private let modelContainer: ModelContainer
    @State private var services: AppServices

    init() {
        let translationSelection = TranslationServiceFactory.make()
        _services = State(
            initialValue: AppServices(
                translationService: translationSelection.service,
                translationMode: translationSelection.mode
            )
        )

        do {
            modelContainer = try ModelContainer(
                for: DomainProfile.self,
                TranslationSession.self,
                TranslationSegment.self
            )
        } catch {
            fatalError("Unable to create local model container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(services)
        }
        .modelContainer(modelContainer)
    }
}
