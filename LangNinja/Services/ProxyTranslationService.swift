import Foundation

actor ProxyTranslationService: TranslationService {
    struct Configuration: Sendable {
        let endpoint: URL
        let timeout: TimeInterval

        init(endpoint: URL, timeout: TimeInterval = 45) {
            self.endpoint = endpoint
            self.timeout = timeout
        }
    }

    private let configuration: Configuration
    private let session: URLSession

    init(configuration: Configuration) {
        self.configuration = configuration

        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.timeoutIntervalForRequest = configuration.timeout
        sessionConfiguration.timeoutIntervalForResource = configuration.timeout
        sessionConfiguration.requestCachePolicy = .reloadIgnoringLocalCacheData
        sessionConfiguration.urlCache = nil
        sessionConfiguration.waitsForConnectivity = true
        self.session = URLSession(configuration: sessionConfiguration)
    }

    func translate(_ request: TranslationRequest) async throws -> TranslationResponse {
        var endpoint = configuration.endpoint
        if !endpoint.path.hasSuffix("/v1/translate") {
            endpoint.append(path: "v1/translate")
        }

        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.cachePolicy = .reloadIgnoringLocalCacheData
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        urlRequest.httpBody = try JSONEncoder().encode(
            ProxyRequest(
                sourceText: request.sourceText,
                sourceLanguage: request.sourceLanguage,
                targetLanguage: request.targetLanguage,
                domainName: request.domainName,
                domainSummary: request.domainSummary,
                expertInstruction: request.expertInstruction,
                terminology: Array(request.terminology.prefix(80)),
                recentContext: Array(request.recentContext.suffix(6)),
                shouldSuggestSessionTitle: request.shouldSuggestSessionTitle,
                sessionTitleLanguage: request.sessionTitleLanguage
            )
        )

        let (data, response) = try await dataWithOneRetry(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TranslationServiceError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw TranslationServiceError.fromHTTPStatus(httpResponse.statusCode)
        }

        let payload: ProxyResponse
        do {
            payload = try JSONDecoder().decode(ProxyResponse.self, from: data)
        } catch {
            throw TranslationServiceError.invalidResponse
        }

        let translatedText = payload.translation
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translatedText.isEmpty else {
            throw TranslationServiceError.emptyTranslation
        }

        return TranslationResponse(
            translatedText: translatedText,
            isDemo: false,
            suggestedSessionTitle: payload.sessionTitle.flatMap {
                SessionTitleGenerator.makeTitle(from: $0)
            }
        )
    }

    private func dataWithOneRetry(
        for request: URLRequest
    ) async throws -> (Data, URLResponse) {
        for attempt in 0...1 {
            do {
                let result = try await session.data(for: request)
                if let response = result.1 as? HTTPURLResponse,
                   [408, 429, 500, 502, 503, 504].contains(response.statusCode),
                   attempt == 0 {
                    try await Task.sleep(for: .milliseconds(500))
                    continue
                }
                return result
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError {
                guard attempt == 0, error.isTransientTranslationFailure else {
                    throw TranslationServiceError.networkUnavailable
                }
                try await Task.sleep(for: .milliseconds(500))
            }
        }
        throw TranslationServiceError.serverUnavailable
    }
}

private struct ProxyRequest: Encodable {
    let sourceText: String
    let sourceLanguage: AppLanguage
    let targetLanguage: AppLanguage
    let domainName: String
    let domainSummary: String
    let expertInstruction: String
    let terminology: [String]
    let recentContext: [String]
    let shouldSuggestSessionTitle: Bool
    let sessionTitleLanguage: AppLanguage

    enum CodingKeys: String, CodingKey {
        case sourceText = "source_text"
        case sourceLanguage = "source_language"
        case targetLanguage = "target_language"
        case domainName = "domain_name"
        case domainSummary = "domain_summary"
        case expertInstruction = "expert_instruction"
        case terminology
        case recentContext = "recent_context"
        case shouldSuggestSessionTitle = "suggest_session_title"
        case sessionTitleLanguage = "session_title_language"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(sourceText, forKey: .sourceText)
        try container.encode(sourceLanguage.name, forKey: .sourceLanguage)
        try container.encode(targetLanguage.name, forKey: .targetLanguage)
        try container.encode(domainName, forKey: .domainName)
        try container.encode(domainSummary, forKey: .domainSummary)
        try container.encode(expertInstruction, forKey: .expertInstruction)
        try container.encode(terminology, forKey: .terminology)
        try container.encode(recentContext, forKey: .recentContext)
        try container.encode(
            shouldSuggestSessionTitle,
            forKey: .shouldSuggestSessionTitle
        )
        try container.encode(
            sessionTitleLanguage.name,
            forKey: .sessionTitleLanguage
        )
    }
}

private struct ProxyResponse: Decodable {
    let translation: String
    let sessionTitle: String?

    enum CodingKeys: String, CodingKey {
        case translation
        case sessionTitle = "session_title"
    }
}
