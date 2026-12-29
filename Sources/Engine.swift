import CoreAudio
import Foundation
import os

// 音の側の監視と、下げたアプリの取り出しの付け外し。
//
// Core Audio の呼び出しは数十ミリ秒待つことがあるので、画面のスレッドでは呼ばない。
// 中の値はすべて queue の上でだけ触る。

let log = Logger(subsystem: "io.kkweb.mixeen", category: "audio")

final class Engine: @unchecked Sendable {
    /// 鳴っているアプリが変わったとき、主スレッドで呼ばれる
    private let onChange: @MainActor @Sendable ([AppIdentity]) -> Void

    private let queue = DispatchQueue(label: "io.kkweb.mixeen.audio", qos: .userInitiated)
    /// 下げてあるアプリだけが入る。100 のアプリには触らない
    private var gains: [String: Float]
    private var isAllowed = false
    private var taps: [TapKey: AppTap] = [:]
    private var systemListeners: [HALListener] = []
    private var processListeners: [AudioObjectID: [HALListener]] = [:]
    private var deviceListeners: [AudioObjectID: [HALListener]] = [:]
    private var isRefreshScheduled = false
    private var isRefreshNeeded = false
    private var isRetryScheduled = false
    private var lastPlaying: [AppIdentity]?

    private struct TapKey: Hashable {
        let app: String
        let route: Route
    }

    init(gains: [String: Float], onChange: @escaping @MainActor @Sendable ([AppIdentity]) -> Void) {
        self.gains = gains
        self.onChange = onChange
    }

    func start() {
        queue.async { [self] in
            listenToSystem()
            refresh()
        }
    }

    /// 許可が無いまま取り出すと、そのアプリが無音になる。確かめられるまで始めず、取り消されたらやめる
    func setAllowed(_ allowed: Bool) {
        queue.async { [self] in
            isAllowed = allowed
            refresh()
        }
    }

    /// 1 以上なら取り出しをやめて、アプリの音をそのまま通す
    func setGain(_ gain: Float, for app: String) {
        queue.async { [self] in
            let wasLowered = gains[app] != nil
            gains[app] = gain < 1 ? gain : nil
            if wasLowered, gain < 1 {
                for (key, tap) in taps where key.app == app { tap.setGain(gain) }
            } else {
                refresh()
            }
        }
    }

    /// 終わる前に呼ぶ。戻った時点で全部のアプリの音が元に戻っている
    func stop() {
        queue.sync {
            systemListeners = []
            processListeners = [:]
            deviceListeners = [:]
            isAllowed = false
            for tap in taps.values { tap.stop() }
            taps = [:]
        }
    }

    // MARK: - 監視

    private func listen(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> HALListener {
        HALListener(object, selector, scope, queue: queue) { [weak self] in self?.scheduleRefresh() }
    }

    private func listenToSystem() {
        systemListeners = [
            listen(HAL.system, kAudioHardwarePropertyProcessObjectList),
            listen(HAL.system, kAudioHardwarePropertyDefaultOutputDevice),
            listen(HAL.system, kAudioHardwarePropertyDevices),
            HALListener(HAL.system, kAudioHardwarePropertyServiceRestarted, queue: queue) { [weak self] in
                self?.serviceRestarted()
            },
        ]
    }

    /// 音の常駐プロセスが落ちて起き直すと、それまでの番号も通知の登録も無効になる
    private func serviceRestarted() {
        taps = [:]
        processListeners = [:]
        deviceListeners = [:]
        listenToSystem()
        refresh()
    }

    /// 最初の通知はすぐ読み直す。待つ間は元の大きさで鳴ってしまうため。
    /// 1つの操作で通知が続けて来るので、続きは少し待って1回にまとめる
    private func scheduleRefresh() {
        guard !isRefreshScheduled else {
            isRefreshNeeded = true
            return
        }
        isRefreshScheduled = true
        refresh()
        queue.asyncAfter(deadline: .now() + .milliseconds(20)) { [weak self] in
            guard let self else { return }
            isRefreshScheduled = false
            if isRefreshNeeded {
                isRefreshNeeded = false
                scheduleRefresh()
            }
        }
    }

    private func refresh() {
        let ids = HAL.ids(HAL.system, kAudioHardwarePropertyProcessObjectList)
        processListeners = processListeners.filter { ids.contains($0.key) }
        for id in ids where processListeners[id] == nil {
            processListeners[id] = [
                listen(id, kAudioProcessPropertyIsRunningOutput),
                listen(id, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput),
            ]
        }
        // 登録してから読む。逆だと、その間の変化を取りこぼす
        let processes = ids.compactMap(AudioProcesses.read)
        updateTaps(processes)

        var seen = Set<AppIdentity>()
        let playing = processes.filter { $0.isPlaying && seen.insert($0.app).inserted }.map(\.app)
        if playing != lastPlaying {
            lastPlaying = playing
            Task { @MainActor [onChange] in onChange(playing) }
        }
    }

    /// 装置がつながりかけのときなど、付けられないことがある。次の通知が来る保証は無いので自分でやり直す
    private func retry() {
        guard !isRetryScheduled else { return }
        isRetryScheduled = true
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.isRetryScheduled = false
            self?.refresh()
        }
    }

    // MARK: - 取り出し

    private func updateTaps(_ processes: [AudioProcess]) {
        var wanted: [TapKey: [AudioObjectID]] = [:]
        if isAllowed, !gains.isEmpty {
            let outputs = Outputs.current()
            // 鳴っていないプロセスにも付けておく。鳴ってから付けると、最初の一瞬だけ元の大きさで出る
            for process in processes where gains[process.app.key] != nil {
                guard let route = outputs.route(for: process.devices) else { continue }
                wanted[TapKey(app: process.app.key, route: route), default: []].append(process.id)
            }
        }

        // 新しいほうを先に付けてから古いほうを外す。逆だと、間の一瞬だけ元の大きさで出る
        for (key, ids) in wanted {
            let gain = gains[key.app] ?? 1
            do {
                if let tap = taps[key] {
                    try tap.setProcesses(ids)
                } else {
                    log.debug("tap \(key.app, privacy: .public) \(key.route.devices.map(\.uid), privacy: .public)")
                    taps[key] = try AppTap(processes: ids, route: key.route, gain: gain)
                }
            } catch {
                log.error("\(key.app, privacy: .public): \(String(describing: error), privacy: .public)")
                taps[key] = nil
                retry()
            }
        }
        for key in taps.keys where wanted[key] == nil {
            taps[key]?.stop()
            taps[key] = nil
        }

        // 使っている装置のサンプルレートと形が変わったら作り直す
        let used = Set(wanted.keys.flatMap { $0.route.devices.map(\.id) })
        deviceListeners = deviceListeners.filter { used.contains($0.key) }
        for id in used where deviceListeners[id] == nil {
            deviceListeners[id] = [
                listen(id, kAudioDevicePropertyNominalSampleRate),
                listen(id, kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeOutput),
            ]
        }
    }
}
