import CoreAudio
import Foundation

// 1アプリ分の音を取り出し、音量を掛けて、そのアプリが使っている装置へ鳴らし直す。
//
// 取り出し口（tap）と出力装置を1つの非公開の装置（aggregate）にまとめると、
// 同じ時計で読み書きできる。消音の指定は「読んでいる間だけ」なので、
// Mixeen が落ちれば元の音がそのまま出る。

/// つまみの位置と、音に掛ける倍率
enum Volume {
    /// 0〜1 の位置を倍率にする。耳は音の大きさを対数で感じるので、そのまま掛けると
    /// 下のほうだけで急に変わる。2乗なら真ん中で約 -12dB になり、半分くらいの大きさに聞こえる
    static func gain(at position: Double) -> Float {
        let clamped = min(max(position, 0), 1)
        return Float(clamped * clamped)
    }
}

/// 音を処理するスレッドと共有する値。
///
/// 音のスレッドでは待ち合わせも確保もできない。4バイトの読み書きは arm64 では途中の値が見えないので、
/// 鍵を掛けずに置いた値をそのまま読む。
final class RenderState: @unchecked Sendable {
    struct Values {
        /// 画面の側が書く
        var target: Float
        /// 音のスレッドだけが書く
        var current: Float
        /// 入力の末尾に並ぶ tap の数。始める前に決まり、変わらない
        var tapCount: Int
        var cycles: UInt32 = 0
        var peak: Float = 0
    }
    let values: UnsafeMutablePointer<Values>

    init(gain: Float, tapCount: Int) {
        values = .allocate(capacity: 1)
        values.initialize(to: Values(target: gain, current: gain, tapCount: tapCount))
    }

    deinit { values.deallocate() }
}

final class AppTap {
    let route: Route
    private(set) var processes: [AudioObjectID]
    private let state: RenderState
    private var taps: [(id: AudioObjectID, description: CATapDescription)] = []
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?

    func setGain(_ gain: Float) {
        state.values.pointee.target = gain * route.scale
    }

    /// 音のスレッドが何回呼ばれたか、取り出した音の最大。確かめるときに見る
    var cycles: UInt32 { state.values.pointee.cycles }
    func takePeak() -> Float {
        defer { state.values.pointee.peak = 0 }
        return state.values.pointee.peak
    }

    init(processes: [AudioObjectID], route: Route, gain: Float) throws {
        self.processes = processes
        self.route = route
        state = RenderState(
            gain: gain * route.scale, tapCount: route.keepsStreams ? route.devices[0].streams.count : 1)
        do {
            try start()
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    /// 同じアプリの中でプロセスが増減したとき。作り直さないので音が途切れない
    func setProcesses(_ processes: [AudioObjectID]) throws {
        guard processes != self.processes else { return }
        for tap in taps {
            tap.description.processes = processes
            var address = HAL.address(kAudioTapPropertyDescription)
            var reference = Unmanaged.passUnretained(tap.description)
            try HAL.check(
                AudioObjectSetPropertyData(
                    tap.id, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: reference)), &reference),
                "tap の対象の変更")
        }
        self.processes = processes
    }

    private func start() throws {
        let main = route.devices[0]
        let descriptions =
            route.keepsStreams
            ? main.streams.indices.map {
                CATapDescription(processes: processes, deviceUID: main.uid, stream: UInt($0))
            } : [CATapDescription(stereoMixdownOfProcesses: processes)]
        for description in descriptions {
            description.name = "Mixeen"
            description.isPrivate = true
            description.muteBehavior = .mutedWhenTapped
            var id = AudioObjectID(kAudioObjectUnknown)
            try HAL.check(AudioHardwareCreateProcessTap(description, &id), "tap の作成")
            taps.append((id, description))
        }

        var composition: [String: Any] = [
            kAudioAggregateDeviceUIDKey: Route.ownPrefix + UUID().uuidString,
            kAudioAggregateDeviceNameKey: "Mixeen",
            kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceMainSubDeviceKey: main.uid,
            // 時計は最初の装置に合わせ、ほかの装置はずれを直しながら付いていく
            kAudioAggregateDeviceSubDeviceListKey: route.devices.enumerated().map { index, device in
                [kAudioSubDeviceUIDKey: device.uid, kAudioSubDeviceDriftCompensationKey: index == 0 ? 0 : 1]
                    as [String: Any]
            },
        ]
        if route.devices.count > 1 { composition[kAudioAggregateDeviceIsStackedKey] = route.isStacked ? 1 : 0 }
        composition[kAudioAggregateDeviceTapListKey] = taps.map {
            [kAudioSubTapUIDKey: $0.description.uuid.uuidString, kAudioSubTapDriftCompensationKey: 1]
        }
        // 音が来るまで待つ。これで鳴り始めの一瞬だけ元の大きさで出ることがなくなり、鳴っていない間は装置も動かさない
        composition[kAudioAggregateDeviceTapAutoStartKey] = 1
        try HAL.check(
            AudioHardwareCreateAggregateDevice(composition as CFDictionary, &aggregate), "装置の作成")

        try HAL.check(
            AudioDeviceCreateIOProcID(aggregate, render, state.values, &proc), "処理の登録")
        try useOnlyTapInput()
        try HAL.check(AudioDeviceStart(aggregate, proc), "処理の開始")
    }

    func stop() {
        if let proc {
            // 戻った時点で音のスレッドは state を触り終えている
            AudioDeviceStop(aggregate, proc)
            AudioDeviceDestroyIOProcID(aggregate, proc)
            self.proc = nil
        }
        if aggregate != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregate)
            aggregate = AudioObjectID(kAudioObjectUnknown)
        }
        for tap in taps { AudioHardwareDestroyProcessTap(tap.id) }
        taps = []
    }

    /// 出力装置がマイクも持っていると、その入力も aggregate に混ざる。
    /// 使わない入力は止める。Bluetooth のイヤホンは、マイクを使い始めると音質の低い通話用に切り替わるため
    private func useOnlyTapInput() throws {
        let count = HAL.ids(aggregate, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).count
        guard count > taps.count, let proc else { return }
        let header = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn)!
        let size = header + count * MemoryLayout<UInt32>.size
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: size, alignment: MemoryLayout<AudioHardwareIOProcStreamUsage>.alignment)
        defer { raw.deallocate() }
        raw.initializeMemory(as: UInt8.self, repeating: 0, count: size)
        raw.storeBytes(of: unsafeBitCast(proc, to: UnsafeMutableRawPointer.self), as: UnsafeMutableRawPointer.self)
        raw.storeBytes(
            of: UInt32(count),
            toByteOffset: MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mNumberStreams)!, as: UInt32.self)
        // tap は装置自身の入力の後ろに並ぶ
        for index in (count - taps.count)..<count {
            raw.storeBytes(of: 1, toByteOffset: header + index * MemoryLayout<UInt32>.size, as: UInt32.self)
        }
        var address = HAL.address(kAudioDevicePropertyIOProcStreamUsage, kAudioObjectPropertyScopeInput)
        try HAL.check(
            AudioObjectSetPropertyData(aggregate, &address, 0, nil, UInt32(size), raw), "使う入力の指定")
    }
}

/// 音のスレッドから呼ばれる。確保・鍵・ログは使えない
private let render: AudioDeviceIOProc = { _, _, input, _, output, _, client in
    guard let state = client?.assumingMemoryBound(to: RenderState.Values.self) else { return noErr }
    let outputs = UnsafeMutableAudioBufferListPointer(output)
    for buffer in outputs {
        if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
    }
    state.pointee.cycles &+= 1

    let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
    let from = state.pointee.current
    let to = state.pointee.target
    var peak = state.pointee.peak

    // 装置自身の入力の後ろに tap が付いている
    let tapCount = state.pointee.tapCount
    let first = inputs.count - tapCount
    guard first >= 0 else { return noErr }
    for index in 0..<min(tapCount, outputs.count) {
        let source = inputs[first + index]
        let sink = outputs[index]
        guard let samples = source.mData?.assumingMemoryBound(to: Float.self),
            let data = sink.mData?.assumingMemoryBound(to: Float.self),
            source.mNumberChannels > 0, sink.mNumberChannels > 0
        else { continue }
        let sourceChannels = Int(source.mNumberChannels)
        let channels = Int(sink.mNumberChannels)
        let frames = min(
            Int(source.mDataByteSize) / (MemoryLayout<Float>.size * sourceChannels),
            Int(sink.mDataByteSize) / (MemoryLayout<Float>.size * channels))
        guard frames > 0 else { continue }
        // 急に変えるとプツッと鳴るので、1回分の間でなだらかに移す
        let step = (to - from) / Float(frames)
        // 左右が別々の流れになっている装置では、1本ずつに書く
        if channels == 1, sourceChannels == 2, outputs.count > 1, outputs[1].mNumberChannels == 1,
            let right = outputs[1].mData?.assumingMemoryBound(to: Float.self)
        {
            var gain = from
            for frame in 0..<min(frames, Int(outputs[1].mDataByteSize) / MemoryLayout<Float>.size) {
                gain += step
                peak = max(peak, abs(samples[frame * 2]), abs(samples[frame * 2 + 1]))
                data[frame] = samples[frame * 2] * gain
                right[frame] = samples[frame * 2 + 1] * gain
            }
            continue
        }
        // 通話中の Bluetooth イヤホンのように1チャンネルしか無ければ、左右を混ぜる
        if channels == 1, sourceChannels == 2 {
            var gain = from
            for frame in 0..<frames {
                gain += step
                let sample = (samples[frame * 2] + samples[frame * 2 + 1]) / 2
                peak = max(peak, abs(sample))
                data[frame] = sample * gain
            }
            continue
        }
        for channel in 0..<min(sourceChannels, channels) {
            var gain = from
            for frame in 0..<frames {
                gain += step
                let sample = samples[frame * sourceChannels + channel]
                peak = max(peak, abs(sample))
                data[frame * channels + channel] = sample * gain
            }
        }
    }
    state.pointee.peak = peak
    state.pointee.current = to
    return noErr
}
