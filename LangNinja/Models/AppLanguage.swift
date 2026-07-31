import Foundation

struct AppLanguage: Identifiable, Hashable, Sendable {
    let code: String
    let name: String
    let shortName: String
    let localeIdentifier: String

    var id: String { code }

    static let supported: [AppLanguage] = [
        .init(code: "zh-Hans", name: "简体中文", shortName: "中文", localeIdentifier: "zh-CN"),
        .init(code: "ja", name: "日语", shortName: "日语", localeIdentifier: "ja-JP"),
        .init(code: "en", name: "英语", shortName: "英语", localeIdentifier: "en-US"),
        .init(code: "ko", name: "韩语", shortName: "韩语", localeIdentifier: "ko-KR")
    ]

    static func language(for code: String) -> AppLanguage {
        supported.first(where: { $0.code == code }) ?? supported[0]
    }
}
