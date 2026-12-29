import AudioToolbox
import CoreAudio
import Foundation

// 確かめるための音。決まった高さの正弦波を、名前で選んだ装置へ鳴らし続ける。
// 引数: <装置の名前か default か stack:UID,UID> <Hz> <秒> [鳴らし始めるまでの秒] [振幅 0-1] [止めたあと残る秒]
// 既定の出力を変えずに BlackHole へ流せるので、本人の音を止めずに測れる。

struct Tone {
    var phase = 0.0
    var step = 0.0
    var amplitude = 0.25
}

func deviceNamed(_ name: String) -> AudioObjectID? {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
    var size: UInt32 = 0
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size)
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / 4)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids)
    return ids.first { id in
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var found: Unmanaged<CFString>?
        AudioObjectGetPropertyData(id, &address, 0, nil, &size, &found)
        return found?.takeRetainedValue() as String? == name
    }
}

/// 自分だけに見える「複数出力装置」を作る。設定を触らずに、2台へ同時に鳴らす場合を試せる
func stack(_ uids: [String]) -> AudioObjectID? {
    let composition: [String: Any] = [
        kAudioAggregateDeviceUIDKey: UUID().uuidString, kAudioAggregateDeviceNameKey: "Tone",
        kAudioAggregateDeviceIsPrivateKey: 1, kAudioAggregateDeviceIsStackedKey: 1,
        kAudioAggregateDeviceMainSubDeviceKey: uids[0],
        kAudioAggregateDeviceSubDeviceListKey: uids.map { [kAudioSubDeviceUIDKey: $0] },
    ]
    var id = AudioObjectID(0)
    return AudioHardwareCreateAggregateDevice(composition as CFDictionary, &id) == noErr ? id : nil
}

@main
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        let hertz = Double(arguments[2])!
        let useDefault = arguments[1] == "default"
        var description = AudioComponentDescription(
            componentType: kAudioUnitType_Output,
            componentSubType: useDefault ? kAudioUnitSubType_DefaultOutput : kAudioUnitSubType_HALOutput,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        var unit: AudioUnit?
        AudioComponentInstanceNew(AudioComponentFindNext(nil, &description)!, &unit)
        if !useDefault {
            let found =
                arguments[1].hasPrefix("stack:")
                ? stack(arguments[1].dropFirst(6).split(separator: ",").map(String.init)) : deviceNamed(arguments[1])
            guard var device = found else { fatalError("no such device") }
            AudioUnitSetProperty(
                unit!, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, 4)
        }
        var format = AudioStreamBasicDescription(
            mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 8,
            mFramesPerPacket: 1, mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        AudioUnitSetProperty(
            unit!, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format,
            UInt32(MemoryLayout.size(ofValue: format)))
        let tone = UnsafeMutablePointer<Tone>.allocate(capacity: 1)
        tone.initialize(
            to: Tone(
                step: 2 * .pi * hertz / 48000, amplitude: arguments.count > 5 ? Double(arguments[5])! : 0.25))
        var callback = AURenderCallbackStruct(
            inputProc: { client, _, _, _, frames, buffers in
                let tone = client.assumingMemoryBound(to: Tone.self)
                let data = UnsafeMutableAudioBufferListPointer(buffers!)[0].mData!.assumingMemoryBound(to: Float.self)
                for frame in 0..<Int(frames) {
                    let sample = Float(sin(tone.pointee.phase) * tone.pointee.amplitude)
                    data[frame * 2] = sample
                    data[frame * 2 + 1] = sample
                    tone.pointee.phase = (tone.pointee.phase + tone.pointee.step)
                        .truncatingRemainder(dividingBy: 2 * .pi)
                }
                return noErr
            }, inputProcRefCon: tone)
        AudioUnitSetProperty(
            unit!, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback,
            UInt32(MemoryLayout.size(ofValue: callback)))
        AudioUnitInitialize(unit!)
        if arguments.count > 4 { Thread.sleep(forTimeInterval: Double(arguments[4])!) }
        AudioOutputUnitStart(unit!)
        Thread.sleep(forTimeInterval: Double(arguments[3])!)
        AudioOutputUnitStop(unit!)
        if arguments.count > 6 { Thread.sleep(forTimeInterval: Double(arguments[6])!) }
    }
}
