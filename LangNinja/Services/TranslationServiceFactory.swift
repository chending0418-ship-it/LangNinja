import Foundation

enum TranslationServiceMode: Sendable, Equatable {
    case demo
    case proxy
    case directDevelopment

    var displayName: String {
        switch self {
        case .demo:
            "本地演示"
        case .proxy:
            "在线翻译"
        case .directDevelopment:
            "开发直连"
        }
    }

    var systemImage: String {
        switch self {
        case .demo:
            "hammer"
        case .proxy:
            "lock.shield"
        case .directDevelopment:
            "wrench.and.screwdriver"
        }
    }

    var isDemo: Bool {
        self == .demo
    }
}

struct TranslationServiceSelection: Sendable {
    let service: any TranslationService
    let mode: TranslationServiceMode
}

enum TranslationServiceFactory {
    private static let proxyEnvironmentKey = "LANGNINJA_TRANSLATION_PROXY_URL"
    private static let directBaseURLEnvironmentKey = "LANGNINJA_VPAI_BASE_URL"
    private static let directAPIKeyEnvironmentKey = "LANGNINJA_VPAI_API_KEY"
    private static let modelEnvironmentKey = "LANGNINJA_VPAI_MODEL"
    private static let proxyInfoKey = "TranslationProxyURL"

    static func make(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundle: Bundle = .main
    ) -> TranslationServiceSelection {
        if let proxyURL = validURL(
            environment[proxyEnvironmentKey] ?? bundle.object(
                forInfoDictionaryKey: proxyInfoKey
            ) as? String
        ) {
            return TranslationServiceSelection(
                service: ProxyTranslationService(
                    configuration: .init(endpoint: proxyURL)
                ),
                mode: .proxy
            )
        }

        #if DEBUG
        if let apiKey = nonempty(environment[directAPIKeyEnvironmentKey]) {
            let baseURL = validURL(environment[directBaseURLEnvironmentKey])
                ?? TranslationModelDefaults.developmentBaseURL
            let model = nonempty(environment[modelEnvironmentKey])
                ?? TranslationModelDefaults.modelName

            return TranslationServiceSelection(
                service: OpenAICompatibleTranslationService(
                    configuration: .init(
                        baseURL: baseURL,
                        apiKey: apiKey,
                        model: model
                    )
                ),
                mode: .directDevelopment
            )
        }
        #endif

        return TranslationServiceSelection(
            service: DemoTranslationService(),
            mode: .demo
        )
    }

    private static func nonempty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func validURL(_ value: String?) -> URL? {
        guard let value = nonempty(value),
              !value.contains("$("),
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme)
        else {
            return nil
        }
        return url
    }
}
