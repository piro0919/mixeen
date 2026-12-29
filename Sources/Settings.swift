import Foundation
import ServiceManagement

// 設定の保存と読み出し。
//
// ログイン時の起動だけは OS 側が持つ状態なので、こちらでは持たず ServiceManagement に問い合わせる。

struct Settings {
    private static let volumesKey = "volumes"
    private static let mutedKey = "muted"
    private static let languageKey = "language"
    var defaults = UserDefaults.standard

    // MARK: - アプリごとの音量

    /// 下げてあるアプリだけを持つ。100 は「触らない」と同じなので残さない
    var volumes: [String: Double] {
        let saved = defaults.dictionary(forKey: Self.volumesKey) as? [String: Double] ?? [:]
        return saved.filter { (0..<1).contains($0.value) }
    }

    func volume(for app: String) -> Double { volumes[app] ?? 1 }

    func setVolume(_ volume: Double, for app: String) {
        var all = volumes
        all[app] = volume < 1 ? max(volume, 0) : nil
        defaults.set(all, forKey: Self.volumesKey)
    }

    // MARK: - ミュート

    var muted: Set<String> { Set(defaults.stringArray(forKey: Self.mutedKey) ?? []) }

    func isMuted(_ app: String) -> Bool { muted.contains(app) }

    func setMuted(_ muted: Bool, for app: String) {
        var all = self.muted
        if muted { all.insert(app) } else { all.remove(app) }
        defaults.set(all.sorted(), forKey: Self.mutedKey)
    }

    /// 実際に鳴らす大きさ。ミュート中は 0、触らないアプリは入らない
    var levels: [String: Double] {
        volumes.merging(muted.map { ($0, 0) }) { _, mutedLevel in mutedLevel }
    }

    func level(for app: String) -> Double { levels[app] ?? 1 }

    // MARK: - 言語

    /// 既定は「システムに従う」。実際にどちらを使うかは Language.resolved が決める
    var language: Language {
        get { defaults.string(forKey: Self.languageKey).flatMap(Language.init(rawValue:)) ?? .system }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.languageKey) }
    }

    // MARK: - ログイン時の起動

    static var launchesAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    static func setLaunchesAtLogin(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
