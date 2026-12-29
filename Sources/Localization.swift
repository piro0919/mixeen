import Foundation

// 表示文字列。
//
// .lproj は使わず Swift の表に置く。ビルドを自前の shell で組んでいて、
// 文字列だけのために資源の仕組みを足すと build.sh が重くなるため。

enum L {
    static func t(_ ja: String, _ en: String) -> String {
        (Locale.preferredLanguages.first ?? "en").hasPrefix("ja") ? ja : en
    }

    static var nothingPlaying: String { t("音が出ているアプリはありません。", "No apps are playing sound.") }
    // 項目の名前は、システム設定の「プライバシーとセキュリティ」に出るものと同じにする
    static var notAllowed: String {
        t(
            "システム設定の「画面収録とシステムオーディオ録音」で Mixeen を許可してください。",
            "Allow Mixeen under “Screen & System Audio Recording” in System Settings.")
    }
    static var launchAtLogin: String { t("ログイン時に起動", "Launch at Login") }
    static var quit: String { t("Mixeen を終了", "Quit Mixeen") }
}
