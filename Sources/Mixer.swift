import Combine
import Foundation

// 一覧の状態。音の側の知らせを受けて行を並べ、つまみの動きを音の側と保存へ渡す。

@MainActor
final class Mixer: ObservableObject {
    @Published private(set) var rows = Rows() {
        didSet {
            guard rows.items.map(\.id) != oldValue.items.map(\.id) else { return }
            log.debug("rows \(self.rows.items.map(\.id), privacy: .public)")
        }
    }
    @Published private(set) var permission = Permission.status
    @Published private(set) var master = Master()

    private let settings = Settings()
    private var engine: Engine!
    private var masterControl: MasterControl!
    private var expiry: Timer?

    private let isDemo: Bool

    /// `demo` は見た目を確かめるとき。並べる .app のパスで、頭に `-` を付けると止まった行、
    /// `@` を付けるとミュート中の行になる。`fixed` を足すと、音量を変えられない出力先の見た目になる
    init(demo: [String]? = nil) {
        isDemo = demo != nil
        engine = Engine(gains: settings.levels.mapValues(Volume.gain)) { [weak self] playing in
            self?.playingChanged(playing)
        }
        masterControl = MasterControl { [weak self] master in
            // 自分で動かしたぶんも知らせが来る。同じ値で描き直さない
            if self?.master != master { self?.master = master }
        }
        if let demo {
            master = demo.contains("fixed") ? Master() : Master(volume: 0.6, isMuted: false)
            permission = demo.first == "denied" ? .denied : .granted
            let apps = demo.filter { $0.hasSuffix(".app") }.map {
                (AppIdentity(path: String($0.drop { "-@".contains($0) })), $0.hasPrefix("-"), $0.hasPrefix("@"))
            }
            let volumes = [1, 0.5, 0.3, 0.75, 0, 0.9]
            rows.update(playing: apps.map(\.0), now: Date()) { key in
                volumes[apps.firstIndex { $0.0.key == key }! % volumes.count]
            }
            rows.update(playing: apps.filter { !$0.1 }.map(\.0), now: Date()) { _ in 1 }
            for app in apps where app.2 { rows.setMuted(true, for: app.0.key) }
        }
    }

    func start() {
        if isDemo { return }
        masterControl.start()
        engine.start()
        if permission == .granted {
            engine.setAllowed(true)
        } else {
            // 初めてなら許可の画面が出る。断ってあれば画面は出ず、すぐ答えが返る
            Permission.request { [weak self] _ in
                Task { @MainActor in self?.refreshPermission() }
            }
        }
    }

    func stop() { engine.stop() }

    /// 許可はシステム設定で後から変えられるので、一覧を開くたびに見直す
    func refreshPermission() {
        let status = Permission.status
        guard !isDemo, status != permission else { return }
        permission = status
        engine.setAllowed(status == .granted)
    }

    func setMasterVolume(_ volume: Double) {
        master = Master(volume: volume, isMuted: master.isMuted.map { _ in false })
        if !isDemo { masterControl.setVolume(volume) }
    }

    func setMasterMuted(_ muted: Bool) {
        master.isMuted = muted
        if !isDemo { masterControl.setMuted(muted) }
    }

    func setVolume(_ volume: Double, for app: String) {
        rows.setVolume(volume, for: app)
        // つまみを動かしたら、聞きたいということなので解除する
        rows.setMuted(false, for: app)
        if isDemo { return }
        settings.setVolume(volume, for: app)
        if settings.isMuted(app) { settings.setMuted(false, for: app) }
        engine.setGain(Volume.gain(at: volume), for: app)
    }

    func setMuted(_ muted: Bool, for app: String) {
        rows.setMuted(muted, for: app)
        if isDemo { return }
        settings.setMuted(muted, for: app)
        engine.setGain(Volume.gain(at: settings.level(for: app)), for: app)
    }

    private func playingChanged(_ playing: [AppIdentity]) {
        rows.update(playing: playing, now: Date(), volume: settings.volume, muted: settings.isMuted)
        scheduleExpiry()
    }

    private func scheduleExpiry() {
        expiry?.invalidate()
        expiry = nil
        guard let next = rows.nextExpiry else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            // Timer は主の実行ループから呼ぶ
            MainActor.assumeIsolated {
                self?.rows.expire(now: Date())
                self?.scheduleExpiry()
            }
        }
        // 一覧を開いてつまんでいる間も動かす
        RunLoop.main.add(timer, forMode: .common)
        expiry = timer
    }
}
