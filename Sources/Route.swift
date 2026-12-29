import CoreAudio
import Foundation

// 取り出した音をどこへ、どう戻すか。
//
// 既定の出力先ではなく、そのアプリがいま使っている装置へ戻す。通話アプリなどは専用の出力先を選べるため。
// 中身が変われば別の経路とみなして作り直す。サンプルレートの変更もここに含まれる。

struct Route: Hashable, Sendable {
    struct Device: Hashable, Sendable {
        let id: AudioObjectID
        let uid: String
        let sampleRate: Double
        /// 出力の流れごとのチャンネル数
        let streams: [Int]

        var channels: Int { streams.reduce(0, +) }
    }

    let devices: [Device]
    /// 複数の装置へ同じ音を出すか（「複数出力装置」）。1台なら関係しない
    let isStacked: Bool
    /// 出力の流れをそのままの形で取り出すか。そうでなければステレオにまとめて取り出す
    let keepsStreams: Bool

    init(devices: [Device], isStacked: Bool, isInsideAggregate: Bool) {
        self.devices = devices
        self.isStacked = isStacked
        // 3チャンネル以上の装置では、まとめると左右以外が失われる。
        // ただし複数出力装置を通った音をそのままの形で取ると、1回分の半分が無音になる（実測）ので、まとめるほうを使う
        keepsStreams = devices.count == 1 && devices[0].channels > 2 && !isInsideAggregate
    }

    /// まとめて取り出すと、最初の装置のチャンネル数で平均された大きさになる。
    /// 16チャンネルで 1/8、2チャンネルでそのまま（実測）。それを元の大きさへ戻す倍率
    var scale: Float {
        keepsStreams ? 1 : max(1, Float(devices.first?.channels ?? 2) / 2)
    }

    static let ownPrefix = "io.kkweb.mixeen."
}

/// 経路を決めるのに要る、いまの装置のつながり
struct Outputs {
    /// 既定の出力先。複数出力装置なら、実際に鳴る中身の装置
    let standard: [AudioObjectID]
    let standardIsStacked: Bool
    let insideAggregate: Set<AudioObjectID>

    static func current() -> Outputs {
        let device: AudioObjectID? = HAL.value(HAL.system, kAudioHardwarePropertyDefaultOutputDevice)
        let parts = device.map(parts) ?? []
        let composition = device.flatMap {
            HAL.object($0, kAudioAggregateDevicePropertyComposition, as: NSDictionary.self)
        }
        let aggregates = HAL.ids(HAL.system, kAudioHardwarePropertyDevices).filter {
            // 自分が作った装置も自分には見える
            isAggregate($0) && HAL.string($0, kAudioDevicePropertyDeviceUID)?.hasPrefix(Route.ownPrefix) == false
        }
        return Outputs(
            standard: parts.isEmpty ? [device].compactMap { $0 } : parts,
            standardIsStacked: (composition?[kAudioAggregateDeviceIsStackedKey] as? Int ?? 0) != 0,
            insideAggregate: Set(aggregates.flatMap(self.parts)))
    }

    /// 鳴っていないプロセスは装置を持たない。鳴り始めるとしたら既定の出力先とみなす
    func route(for devices: [AudioObjectID]) -> Route? {
        let ids = devices.isEmpty ? standard : devices
        let found = ids.compactMap { id -> Route.Device? in
            guard let uid = HAL.string(id, kAudioDevicePropertyDeviceUID),
                let rate: Double = HAL.value(id, kAudioDevicePropertyNominalSampleRate)
            else { return nil }
            let streams = HAL.ids(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput).map {
                (HAL.value($0, kAudioStreamPropertyVirtualFormat) as AudioStreamBasicDescription?)
                    .map { Int($0.mChannelsPerFrame) } ?? 0
            }
            return Route.Device(id: id, uid: uid, sampleRate: rate, streams: streams)
        }
        guard !found.isEmpty, found[0].channels > 0 else { return nil }
        return Route(
            devices: found, isStacked: Set(ids) == Set(standard) ? standardIsStacked : true,
            isInsideAggregate: insideAggregate.contains(found[0].id))
    }

    private static func isAggregate(_ id: AudioObjectID) -> Bool {
        HAL.value(id, kAudioObjectPropertyClass) == kAudioAggregateDeviceClassID
    }

    private static func parts(_ id: AudioObjectID) -> [AudioObjectID] {
        isAggregate(id) ? HAL.ids(id, kAudioAggregateDevicePropertyActiveSubDeviceList) : []
    }
}
