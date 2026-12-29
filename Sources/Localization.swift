import Foundation

// 表示文字列。
//
// .lproj は使わず Swift の表に置く。ビルドを自前の shell で組んでいて、
// 文字列だけのために資源の仕組みを足すと build.sh が重くなるため。

enum Language: String, CaseIterable {
    case system, ja, en

    /// 実際に使う言語。既定は英語で、環境が日本語のときだけ日本語にする
    static var resolved: Language { resolve(Settings().language, preferred: Locale.preferredLanguages.first) }

    static func resolve(_ chosen: Language, preferred: String?) -> Language {
        guard chosen == .system else { return chosen }
        return preferred?.hasPrefix("ja") == true ? .ja : .en
    }

    var label: String {
        switch self {
        case .system: return L.t("システムに従う", "Follow system")
        case .ja: return "日本語"
        case .en: return "English"
        }
    }
}

enum L {
    static func t(_ ja: String, _ en: String) -> String {
        Language.resolved == .ja ? ja : en
    }

    static var nothingPlaying: String { t("音が出ているアプリはありません。", "No apps are playing sound.") }
    // 項目の名前は、システム設定の「プライバシーとセキュリティ」に出るものと同じにする
    static var notAllowed: String {
        t(
            "システム設定の「画面収録とシステムオーディオ録音」で Mixeen を許可してください。",
            "Allow Mixeen under “Screen & System Audio Recording” in System Settings.")
    }

    static var wholeMac: String { t("Mac 全体", "Mac") }
    static func mute(_ app: String) -> String { t("\(app) をミュート", "Mute \(app)") }
    static func unmute(_ app: String) -> String { t("\(app) のミュートを解除", "Unmute \(app)") }

    // 右クリックのメニュー
    static var settings: String { t("設定…", "Settings…") }
    static var quit: String { t("Mixeen を終了", "Quit Mixeen") }

    // 設定ウィンドウ
    static var settingsTitle: String { t("Mixeen の設定", "Mixeen Settings") }
    static var launchAtLogin: String { t("ログイン時に起動する", "Launch at login") }
    static var language: String { t("言語", "Language") }
    static var checkForUpdates: String { t("更新を確認", "Check for updates") }
    static func launchToggleFailed(_ reason: String) -> String {
        t("切り替えられませんでした: \(reason)", "Could not change it: \(reason)")
    }
}
