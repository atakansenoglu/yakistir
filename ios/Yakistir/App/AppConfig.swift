import Foundation

/// Values injected at build time from Config.xcconfig / Secrets.xcconfig via Info.plist.
enum AppConfig {
    static let apiBaseURL: URL = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "YakistirAPIBaseURL") as? String ?? ""
        return URL(string: raw) ?? URL(string: "https://yakistir.vercel.app")!
    }()

    static let appKey: String = {
        (Bundle.main.object(forInfoDictionaryKey: "YakistirAppKey") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    static var hasAppKey: Bool { !appKey.isEmpty }
}
