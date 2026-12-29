import CoreAudio
import Foundation
import os

// Core Audio の値の読み書きの下請け。
//
// AudioObjectGetPropertyData は C の口なので、大きさの計算とポインタの受け渡しをここに閉じ込める。

struct HALError: Error, CustomStringConvertible {
    let what: String
    let status: OSStatus

    var description: String { "\(what): \(HAL.fourCC(status))" }
}

enum HAL {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// 1つの値。読めなければ nil（相手のプロセスや装置が消えた直後には普通に起きる）
    static func value<T: BitwiseCopyable>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, as type: T.Type = T.self
    ) -> T? {
        var address = address(selector, scope)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { buffer -> T? in
            let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, buffer.baseAddress!)
            guard status == noErr, size == UInt32(MemoryLayout<T>.size) else { return nil }
            return buffer[0]
        }
    }

    static func isSettable(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> Bool {
        var address = address(selector, scope)
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(object, &address, &settable) == noErr && settable.boolValue
    }

    @discardableResult
    static func set<T: BitwiseCopyable>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, to value: T
    ) -> Bool {
        var address = address(selector, scope)
        return withUnsafePointer(to: value) {
            AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), $0) == noErr
        }
    }

    static func ids(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var address = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var result = [AudioObjectID](
            repeating: kAudioObjectUnknown, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr else { return [] }
        // 大きさを聞いてから読むまでに減ることがある
        return Array(result.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    /// CFString や CFDictionary のように、参照を受け取る値
    static func object<T: AnyObject>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, as type: T.Type = T.self
    ) -> T? {
        guard let raw: UnsafeRawPointer? = value(object, selector), let raw else { return nil }
        // HAL は参照を1つ増やして渡してくる
        return Unmanaged<AnyObject>.fromOpaque(raw).takeRetainedValue() as? T
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        self.object(object, selector, as: NSString.self) as String?
    }

    static func check(_ status: OSStatus, _ what: String) throws {
        if status != noErr { throw HALError(what: what, status: status) }
    }

    /// Core Audio の失敗の番号は4文字の符号になっていることが多い
    static func fourCC(_ status: OSStatus) -> String {
        let bytes = withUnsafeBytes(of: UInt32(bitPattern: status).bigEndian, Array.init)
        guard bytes.allSatisfy({ (32..<127).contains($0) }) else { return "\(status)" }
        return "'\(String(decoding: bytes, as: UTF8.self))'"
    }
}

/// 値の変化の通知。手放すと止まる。
///
/// ブロックを渡す口（AudioObjectAddPropertyListenerBlock）は使わない。Swift から渡すと毎回別のブロックに
/// 変換され、外すときに一致せず、通知が残り続ける（実測）。関数を渡す口に番号を添え、番号から処理を引く
final class HALListener {
    private struct Entry: Sendable {
        let queue: DispatchQueue
        let handler: @Sendable () -> Void
    }
    private struct Table {
        var next = 1
        var entries: [Int: Entry] = [:]
    }
    private static let table = OSAllocatedUnfairLock(initialState: Table())

    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let token: Int

    private static let callback: AudioObjectPropertyListenerProc = { _, _, _, client in
        let token = Int(bitPattern: client)
        if let entry = table.withLock({ $0.entries[token] }) { entry.queue.async(execute: entry.handler) }
        return noErr
    }

    init(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        queue: DispatchQueue, _ handler: @escaping @Sendable () -> Void
    ) {
        self.object = object
        self.address = HAL.address(selector, scope)
        let entry = Entry(queue: queue, handler: handler)
        token = Self.table.withLock { table in
            defer { table.next += 1 }
            table.entries[table.next] = entry
            return table.next
        }
        AudioObjectAddPropertyListener(object, &address, Self.callback, UnsafeMutableRawPointer(bitPattern: token))
    }

    deinit {
        // 相手がもう消えていれば失敗するが、そのときは外すものも無い
        AudioObjectRemovePropertyListener(object, &address, Self.callback, UnsafeMutableRawPointer(bitPattern: token))
        _ = Self.table.withLock { [token] in $0.entries.removeValue(forKey: token) }
    }
}
