import Foundation

// 一覧に何を並べるか。時刻を外から渡すので、待たずに確かめられる。

struct Row: Identifiable, Equatable {
    let app: AppIdentity
    /// つまみの位置。0〜1
    var volume: Double
    /// ミュート中もつまみの位置は変えない。解除したときに戻す先になる
    var isMuted = false
    /// 音が止まった時刻。鳴っていれば nil
    var stoppedAt: Date?

    var id: String { app.key }
    var isPlaying: Bool { stoppedAt == nil }
}

struct Rows: Equatable {
    /// 止まったアプリを残す時間。一時停止の間も音量を変えられるようにするため
    static let grace: TimeInterval = 5 * 60

    private(set) var items: [Row] = []

    /// 並びは先に鳴ったものから。後から入れ替えると、つまんでいる行が動いてしまう
    mutating func update(
        playing: [AppIdentity], now: Date, volume: (String) -> Double, muted: (String) -> Bool = { _ in false }
    ) {
        let keys = Set(playing.map(\.key))
        for index in items.indices {
            if keys.contains(items[index].id) {
                items[index].stoppedAt = nil
            } else if items[index].stoppedAt == nil {
                items[index].stoppedAt = now
            }
        }
        for app in playing where !items.contains(where: { $0.id == app.key }) {
            items.append(Row(app: app, volume: volume(app.key), isMuted: muted(app.key)))
        }
        expire(now: now)
    }

    mutating func expire(now: Date) {
        items.removeAll { row in row.stoppedAt.map { now.timeIntervalSince($0) >= Self.grace } ?? false }
    }

    /// 次にどれかが消える時刻
    var nextExpiry: Date? {
        items.compactMap(\.stoppedAt).min()?.addingTimeInterval(Self.grace)
    }

    mutating func setVolume(_ volume: Double, for key: String) {
        guard let index = items.firstIndex(where: { $0.id == key }) else { return }
        items[index].volume = volume
    }

    mutating func setMuted(_ muted: Bool, for key: String) {
        guard let index = items.firstIndex(where: { $0.id == key }) else { return }
        items[index].isMuted = muted
    }
}
