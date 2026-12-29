import CoreAudio
import Foundation

/// 画面も音も出さずに、計算だけを確かめる。`./Mixeen.app/Contents/MacOS/Mixeen --selftest` で走る
@MainActor
enum SelfTest {
    private static var failures = 0

    static func run() -> Int32 {
        failures = 0

        // 音量の計算
        do {
            check(Volume.gain(at: 1) == 1, "100 はそのまま")
            check(Volume.gain(at: 0) == 0, "0 は無音")
            check(abs(20 * log10(Volume.gain(at: 0.5)) + 12.04) < 0.01, "50 は約 -12dB")
            check(Volume.gain(at: 1.5) == 1 && Volume.gain(at: -1) == 0, "範囲の外は端に丸める")
            check(
                stride(from: 0.0, to: 1, by: 0.01).allSatisfy { Volume.gain(at: $0) < Volume.gain(at: $0 + 0.01) },
                "右へ動かすほど必ず大きい")
        }

        // Mac 全体の音量
        do {
            check(Master().position == 1, "音量を持たない出力先は、つまみを最大に置く")
            check(Master(volume: 0, isMuted: nil).position == 0, "0 は 0 のまま")
        }

        // 補助プロセスのまとめ方
        do {
            func app(_ path: String) -> String? { AudioProcesses.outermostApp(in: path) }
            check(
                app(
                    "/Applications/Google Chrome.app/Contents/Frameworks/F.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"
                )
                    == "/Applications/Google Chrome.app", "補助プロセスは一番外側の .app にまとめる")
            check(app("/Applications/Zoom.app/Contents/MacOS/zoom") == "/Applications/Zoom.app", "本体はそのまま")
            check(app("/usr/sbin/systemsoundserverd") == nil, "アプリに属さないものは並べない")
            check(app("/tmp/tool.app") == nil, "末尾の実行ファイルの名前は入れ物とみなさない")
            check(
                app(
                    "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU"
                ) == nil, "WebKit のプロセスはパスでは決まらない")
        }

        // 5分の猶予
        do {
            let a = AppIdentity(path: "/A.app", key: "a")
            let b = AppIdentity(path: "/B.app", key: "b")
            let t0 = Date(timeIntervalSinceReferenceDate: 0)
            func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }
            var rows = Rows()
            rows.update(playing: [a, b], now: t0) { $0 == "a" ? 0.3 : 1 }
            check(rows.items.map(\.id) == ["a", "b"] && rows.items[0].volume == 0.3, "鳴った順に、覚えた音量で並ぶ")
            check(rows.nextExpiry == nil, "鳴っている間は消える予定が無い")
            rows.update(playing: [b], now: at(10)) { _ in 1 }
            check(rows.items.map(\.id) == ["a", "b"] && !rows.items[0].isPlaying, "止まっても並びは変わらず残る")
            rows.setVolume(0.5, for: "a")
            check(rows.items[0].volume == 0.5, "止まっていても音量を変えられる")
            rows.setMuted(true, for: "a")
            check(rows.items[0].isMuted && rows.items[0].volume == 0.5, "ミュートしてもつまみの位置は残る")
            check(rows.nextExpiry == at(310), "止まってから5分後に消える")
            rows.update(playing: [], now: at(100)) { _ in 1 }
            check(rows.nextExpiry == at(310), "ほかのアプリが止まっても、先に止まったほうの時刻は延びない")
            rows.expire(now: at(309.9))
            check(rows.items.count == 2, "5分になる前は残る")
            rows.expire(now: at(310))
            check(rows.items.map(\.id) == ["b"], "5分たったら消える")
            rows.update(playing: [b], now: at(350)) { _ in 1 }
            check(rows.items[0].isPlaying && rows.nextExpiry == nil, "猶予の間に鳴り直せば戻る")
            rows.update(playing: [a, b], now: at(360)) { _ in 0.5 }
            check(rows.items.map(\.id) == ["b", "a"] && rows.items[1].volume == 0.5, "消えたあとに鳴れば、後ろに覚えた音量で並ぶ")
        }

        // 保存
        do {
            let name = "io.kkweb.mixeen.selftest"
            UserDefaults.standard.removePersistentDomain(forName: name)
            let settings = Settings(defaults: UserDefaults(suiteName: name)!)
            check(settings.volume(for: "a") == 1, "覚えていなければ 100")
            settings.setVolume(0.25, for: "a")
            settings.setVolume(0, for: "b")
            let reopened = Settings(defaults: UserDefaults(suiteName: name)!)
            check(reopened.volume(for: "a") == 0.25 && reopened.volume(for: "b") == 0, "下げた音量を覚える。0 も覚える")
            settings.setVolume(1, for: "a")
            check(settings.volumes.keys.sorted() == ["b"], "100 に戻したら記録を消す")
            settings.setVolume(0.25, for: "a")
            settings.setMuted(true, for: "a")
            settings.setMuted(true, for: "c")
            check(reopened.isMuted("a") && !reopened.isMuted("b"), "ミュートを覚える")
            check(reopened.levels == ["a": 0, "b": 0, "c": 0], "ミュート中は 0 で鳴らす。100 のアプリも含む")
            settings.setMuted(false, for: "a")
            settings.setMuted(false, for: "c")
            check(settings.level(for: "a") == 0.25 && settings.level(for: "c") == 1, "解除すると元の音量に戻る")
            UserDefaults.standard.removePersistentDomain(forName: name)
        }

        // 言語
        do {
            check(Language.resolve(.system, preferred: "ja-JP") == .ja, "日本語の環境では日本語")
            check(Language.resolve(.system, preferred: "fr-FR") == .en, "ほかの言語の環境では英語")
            check(Language.resolve(.system, preferred: nil) == .en, "環境の言語が取れなければ英語")
            check(Language.resolve(.en, preferred: "ja-JP") == .en, "選んだ言語が環境より優先")
            let name = "io.kkweb.mixeen.selftest"
            UserDefaults.standard.removePersistentDomain(forName: name)
            let settings = Settings(defaults: UserDefaults(suiteName: name)!)
            check(settings.language == .system, "選んでいなければシステムに従う")
            settings.language = .ja
            check(Settings(defaults: UserDefaults(suiteName: name)!).language == .ja, "選んだ言語を覚える")
            UserDefaults.standard.removePersistentDomain(forName: name)
        }

        // 音を戻す経路
        do {
            func device(_ streams: [Int], rate: Double = 48000) -> Route.Device {
                Route.Device(id: 1, uid: "d", sampleRate: rate, streams: streams)
            }
            func route(_ devices: [Route.Device], inside: Bool = false) -> Route {
                Route(devices: devices, isStacked: true, isInsideAggregate: inside)
            }
            check(route([device([2])]).scale == 1 && !route([device([2])]).keepsStreams, "2チャンネルはまとめて取り、そのままの大きさ")
            check(route([device([1])]).scale == 1, "1チャンネルでも大きくしない")
            check(route([device([8])]).keepsStreams && route([device([8])]).scale == 1, "多チャンネルは形を保つ")
            let mixed = route([device([16])], inside: true)
            check(!mixed.keepsStreams && mixed.scale == 8, "複数出力装置の中の16チャンネルは、まとめて8倍に戻す")
            check(route([device([2]), device([16])]).scale == 1, "倍率は最初の装置で決まる")
            check(route([device([2])]) != route([device([2], rate: 44100)]), "サンプルレートが変われば別の経路")
        }

        print(failures == 0 ? "全部通りました" : "\(failures) 件こけました")
        return failures == 0 ? 0 : 1
    }

    private static func check(_ condition: Bool, _ what: String) {
        print(condition ? "  ok   \(what)" : "  NG   \(what)")
        if !condition { failures += 1 }
    }
}
