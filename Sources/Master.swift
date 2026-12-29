import AudioToolbox
import CoreAudio
import Foundation

// Mac 全体の音量。既定の出力先が持つ値をそのまま読み書きする。
//
// 音量キーやコントロールセンターと同じ値なので、こちらでは覚えず、変わるたびに読み直す。

struct Master: Equatable {
    /// つまみの位置。0〜1。変えられない出力先なら nil
    var volume: Double?
    /// ミュートを持たない出力先なら nil
    var isMuted: Bool?

    /// 音量を持たない出力先は、いつも最大で鳴る
    var position: Double { volume ?? 1 }
}

/// 1台の出力先の音量
struct OutputVolume {
    static let selectors = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]
    static let scope = kAudioObjectPropertyScopeOutput

    let device: AudioObjectID

    /// 読めても書けない装置がある。つまみが動くのに音が変わらないことになるので、無いものとして扱う
    var current: Master {
        var master = Master()
        if HAL.isSettable(device, Self.selectors[0], Self.scope),
            let volume: Float32 = HAL.value(device, Self.selectors[0], Self.scope)
        {
            master.volume = Double(volume)
        }
        if HAL.isSettable(device, Self.selectors[1], Self.scope),
            let muted: UInt32 = HAL.value(device, Self.selectors[1], Self.scope)
        {
            master.isMuted = muted != 0
        }
        return master
    }

    func setVolume(_ volume: Double) {
        HAL.set(device, Self.selectors[0], Self.scope, to: Float32(min(max(volume, 0), 1)))
    }

    func setMuted(_ muted: Bool) {
        HAL.set(device, Self.selectors[1], Self.scope, to: UInt32(muted ? 1 : 0))
    }
}

/// 既定の出力先を追いかけ、音量かミュートか出力先そのものが変わるたびに知らせる
@MainActor
final class MasterControl {
    private var output: OutputVolume?
    private var defaultListener: HALListener?
    private var listeners: [HALListener] = []
    private let onChange: (Master) -> Void

    init(onChange: @escaping (Master) -> Void) {
        self.onChange = onChange
    }

    func start() {
        defaultListener = HALListener(HAL.system, kAudioHardwarePropertyDefaultOutputDevice, queue: .main) {
            [weak self] in MainActor.assumeIsolated { self?.follow() }
        }
        follow()
    }

    func setVolume(_ volume: Double) {
        guard let output else { return }
        // 先に解除すると、元の音量が一瞬鳴る
        output.setVolume(volume)
        if output.current.isMuted == true { output.setMuted(false) }
    }

    func setMuted(_ muted: Bool) {
        output?.setMuted(muted)
    }

    private func follow() {
        let device: AudioObjectID? = HAL.value(HAL.system, kAudioHardwarePropertyDefaultOutputDevice)
        output = device.flatMap { $0 == kAudioObjectUnknown ? nil : OutputVolume(device: $0) }
        listeners =
            output.map { output in
                OutputVolume.selectors.map { selector in
                    HALListener(output.device, selector, OutputVolume.scope, queue: .main) { [weak self] in
                        MainActor.assumeIsolated { self?.read() }
                    }
                }
            } ?? []
        read()
    }

    private func read() {
        onChange(output?.current ?? Master())
    }
}
