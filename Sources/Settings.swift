import Foundation
import ServiceManagement

// 設定の保存と読み出し。
//
// ログイン時の起動だけは OS 側が持つ状態なので、こちらでは持たず ServiceManagement に問い合わせる。

struct Settings {
    private static let volumesKey = "volumes"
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
