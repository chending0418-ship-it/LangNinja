import Foundation

struct TranslationRequest: Sendable {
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
}

struct TranslationResponse: Sendable {
    let translatedText: String
    let isDemo: Bool
    let suggestedSessionTitle: String?
}

protocol TranslationService: Sendable {
    func translate(_ request: TranslationRequest) async throws -> TranslationResponse
}

enum TranslationServiceError: LocalizedError {
    case invalidConfiguration
    case invalidResponse
    case unauthorized
    case rateLimited
    case modelUnavailable
    case serverUnavailable
    case networkUnavailable
    case emptyTranslation

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            "翻译服务配置不完整。"
        case .invalidResponse:
            "翻译服务返回了无法解析的结果。"
        case .unauthorized:
            "翻译服务鉴权失败，请检查服务端配置。"
        case .rateLimited:
            "翻译请求较多，请稍后再试。"
        case .modelUnavailable:
            "当前翻译模型不可用，请检查模型配置。"
        case .serverUnavailable:
            "翻译服务暂时不可用，请稍后再试。"
        case .networkUnavailable:
            "网络连接不可用，请检查网络后重试。"
        case .emptyTranslation:
            "翻译服务没有返回译文。"
        }
    }

    static func fromHTTPStatus(_ statusCode: Int) -> TranslationServiceError {
        switch statusCode {
        case 401, 403:
            .unauthorized
        case 404:
            .modelUnavailable
        case 408, 429:
            .rateLimited
        case 500...599:
            .serverUnavailable
        default:
            .invalidResponse
        }
    }
}

extension URLError {
    var isTransientTranslationFailure: Bool {
        switch code {
        case .timedOut,
             .cannotFindHost,
             .cannotConnectToHost,
             .networkConnectionLost,
             .dnsLookupFailed,
             .notConnectedToInternet,
             .internationalRoamingOff,
             .callIsActive,
             .dataNotAllowed:
            true
        default:
            false
        }
    }
}

actor DemoTranslationService: TranslationService {
    private let knownTranslations: [String: String] = [
        "ja|zh-Hans|ここは送りバントでしょう。": "这里应该会采用牺牲触击战术。",
        "ja|zh-Hans|ここは送りバントでしょう": "这里应该会采用牺牲触击战术。",
        "en|zh-Hans|He hit a walk-off single in the ninth.": "他在九局下击出再见安打。",
        "zh-Hans|ja|为什么这里要采用牺牲触击？": "なぜここで送りバントをするのですか？",
        "zh-Hans|en|很高兴认识你。": "Nice to meet you.",
        "en|zh-Hans|Nice to meet you.": "很高兴认识你。",
        "ko|zh-Hans|만나서 반갑습니다.": "很高兴认识你。"
    ]

    func translate(_ request: TranslationRequest) async throws -> TranslationResponse {
        try await Task.sleep(for: .milliseconds(280))

        let key = [
            request.sourceLanguage.code,
            request.targetLanguage.code,
            request.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        ].joined(separator: "|")

        let translatedText: String
        if let known = knownTranslations[key] {
            translatedText = known
        } else {
            let prefix: String
            switch request.targetLanguage.code {
            case "ja":
                prefix = "ローカルデモ翻訳"
            case "en":
                prefix = "Local demo translation"
            case "ko":
                prefix = "로컬 데모 번역"
            default:
                prefix = "本地演示译文"
            }
            translatedText = "\(prefix)：\(request.sourceText)"
        }

        let titleSource = request.sourceLanguage.code == request.sessionTitleLanguage.code
            ? request.sourceText
            : translatedText

        return TranslationResponse(
            translatedText: translatedText,
            isDemo: true,
            suggestedSessionTitle: request.shouldSuggestSessionTitle
                ? SessionTitleGenerator.makeTitle(from: titleSource)
                : nil
        )
    }
}

enum SessionTitleGenerator {
    static func makeTitle(from text: String, maximumLength: Int = 18) -> String? {
        var cleanText = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let demoPrefixes = [
            "本地演示译文：",
            "Local demo translation：",
            "Local demo translation:",
            "ローカルデモ翻訳：",
            "로컬 데모 번역："
        ]
        for prefix in demoPrefixes where cleanText.hasPrefix(prefix) {
            cleanText.removeFirst(prefix.count)
            cleanText = cleanText.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let sentenceEnd = cleanText.firstIndex(where: { "。！？.!?".contains($0) }) {
            cleanText = String(cleanText[..<sentenceEnd])
        }

        cleanText = cleanText
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "“”‘’\"' "))

        guard !cleanText.isEmpty,
              !["null", "nil", "none"].contains(cleanText.lowercased())
        else {
            return nil
        }
        guard cleanText.count > maximumLength else { return cleanText }
        return String(cleanText.prefix(maximumLength)) + "…"
    }
}
