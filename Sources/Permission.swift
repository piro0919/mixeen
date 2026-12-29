import Foundation

// 収録の許可（システムオーディオ録音）。
//
// tap を作る API は、許可が無くても成功して無音を返す。そのまま鳴らし直すとアプリが黙るので、
// 始める前に許可を確かめる必要がある。確かめる公開の API は macOS 27 の SDK に見当たらず、
// TCC の非公開の関数を実行時に探して使う。

enum Permission {
    enum Status { case granted, denied, unknown }

    private static var service: CFString { "kTCCServiceAudioCapture" as CFString }
    // dlopen の戻り値は書き換えない。閉じることも無い
    nonisolated(unsafe) private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private typealias Request =
        @convention(c) (
            CFString, CFDictionary?, @escaping @convention(block) @Sendable (Bool) -> Void
        ) -> Void

    static var status: Status {
        guard let handle, let symbol = dlsym(handle, "TCCAccessPreflight") else { return .unknown }
        switch unsafeBitCast(symbol, to: Preflight.self)(service, nil) {
        case 0: return .granted
        case 1: return .denied
        default: return .unknown
        }
    }

    /// まだ答えていなければ許可の画面が出る。答え済みなら画面は出ず、その答えが返る
    static func request(_ completion: @escaping @Sendable (Bool) -> Void) {
        guard let handle, let symbol = dlsym(handle, "TCCAccessRequest") else {
            completion(false)
            return
        }
        unsafeBitCast(symbol, to: Request.self)(service, nil, completion)
    }
}
