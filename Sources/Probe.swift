import CoreAudio
import Foundation

// 画面を通さずに音の部分だけを見る口。表示や音がおかしいときはまずこれを見る。
// 許可はアプリに付くので、端末から直接ではなく open で起こす:
//   open -n -W --stdout out.txt Mixeen.app --args --tap <bundle ID> <音量 0-100> <秒> [装置の名前]

enum Probe {
    /// いま音を扱っているプロセスの一覧
    static func list() {
        print("permission \(Permission.status)")
        for process in AudioProcesses.current() {
            let devices = process.devices.map { HAL.string($0, kAudioObjectPropertyName) ?? "?" }
            print("\(process.isPlaying ? "playing" : "idle   ") \(process.pid) \(process.app.key) \(devices)")
        }
    }

    /// 1アプリだけを指定の音量にして、指定の秒数だけ続ける
    static func tap(key: String, volume: Double, seconds: Double, deviceName: String?) -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        print("permission \(Permission.status)")
        if Permission.status != .granted {
            let done = DispatchSemaphore(value: 0)
            Permission.request { granted in
                print("request -> \(granted)")
                done.signal()
            }
            done.wait()
            guard Permission.status == .granted else { return 1 }
        }
        let processes = AudioProcesses.current().filter { $0.app.key == key }
        // 鳴っていないアプリは装置を持たないので、名前で渡せるようにしておく
        let named = HAL.ids(HAL.system, kAudioHardwarePropertyDevices)
            .filter { deviceName != nil && HAL.string($0, kAudioObjectPropertyName) == deviceName }
        let devices = named.isEmpty ? processes.first(where: \.isPlaying)?.devices ?? [] : named
        guard !processes.isEmpty, let route = Outputs.current().route(for: devices) else {
            print("no output device for \(key)")
            return 1
        }
        print("route \(route) scale \(route.scale)")
        do {
            let began = Date()
            let tap = try AppTap(processes: processes.map(\.id), route: route, gain: Volume.gain(at: volume / 100))
            print("started in \(Int(Date().timeIntervalSince(began) * 1000)) ms")
            // 1秒ごとに、呼ばれた回数と取り出した音の最大を出す
            for _ in 0..<Int(seconds) {
                Thread.sleep(forTimeInterval: 1)
                print("cycles \(tap.cycles) peak \(tap.takePeak())")
            }
            tap.stop()
            return 0
        } catch {
            print("failed \(error)")
            return 1
        }
    }
}
