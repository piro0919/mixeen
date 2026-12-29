import CoreAudio
import Foundation

// 音を扱っているプロセスと、それがどのアプリのものか。
//
// Chrome のように音を補助プロセスから出すアプリがある。利用者から見れば1つのアプリなので、
// 補助プロセスは親のアプリにまとめる。

/// 一覧の1行になるアプリ
struct AppIdentity: Hashable, Sendable {
    /// `/Applications/Google Chrome.app` のような、一番外側の .app
    let path: String
    /// 音量を覚えるときの名前。bundle ID が無ければパス
    let key: String

    init(path: String) {
        self.path = path
        key = Bundle(path: path)?.bundleIdentifier ?? path
    }

    init(path: String, key: String) {
        self.path = path
        self.key = key
    }
}

struct AudioProcess: Sendable, Equatable {
    let id: AudioObjectID
    let pid: pid_t
    let app: AppIdentity
    let isPlaying: Bool
    /// いま音を出している装置
    let devices: [AudioObjectID]
}

enum AudioProcesses {
    /// 音を扱っているアプリのプロセスを全部。鳴っていないものも含む
    static func current() -> [AudioProcess] {
        HAL.ids(HAL.system, kAudioHardwarePropertyProcessObjectList).compactMap(read)
    }

    static func read(_ id: AudioObjectID) -> AudioProcess? {
        guard let pid: pid_t = HAL.value(id, kAudioProcessPropertyPID), pid != getpid(),
            let app = app(of: pid)
        else { return nil }
        let playing: UInt32 = HAL.value(id, kAudioProcessPropertyIsRunningOutput) ?? 0
        return AudioProcess(
            id: id, pid: pid, app: app, isPlaying: playing != 0,
            devices: HAL.ids(id, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput))
    }

    /// プロセスの持ち主のアプリ。アプリに属さない常駐プロセスは nil
    static func app(of pid: pid_t) -> AppIdentity? {
        if let own = executablePath(of: pid).flatMap(outermostApp) { return AppIdentity(path: own) }
        // Safari の音は WebKit の GPU プロセスから出て、実行ファイルは Safari.app の外にある。
        // OS が覚えている「責任を持つプロセス」をたどる
        guard let responsible = responsiblePID(of: pid), responsible != pid else { return nil }
        return executablePath(of: responsible).flatMap(outermostApp).map { AppIdentity(path: $0) }
    }

    /// パスの中で一番外側の .app まで。`A.app/…/A Helper.app/…` は `A.app` になる
    static func outermostApp(in path: String) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        // 末尾は実行ファイルなので、入れ物だけを見る
        guard let index = parts.dropLast().firstIndex(where: { $0.hasSuffix(".app") && $0 != ".app" }) else {
            return nil
        }
        return parts[...index].joined(separator: "/")
    }

    static func executablePath(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }

    private typealias Responsible = @convention(c) (pid_t) -> pid_t
    /// 公開の API には無い。無くなっていたら、Safari のように外から音を出すアプリが並ばなくなるだけで済む
    private static let responsible: Responsible? = dlsym(
        UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid"
    ).map { unsafeBitCast($0, to: Responsible.self) }

    private static func responsiblePID(of pid: pid_t) -> pid_t? {
        guard let found = responsible?(pid), found > 0 else { return nil }
        return found
    }
}
