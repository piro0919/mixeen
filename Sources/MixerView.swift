import AppKit
import SwiftUI

// 一覧の中身。寸法は macOS 27 のコントロールセンターの「サウンド」に合わせる
// （幅 292、左右の余白 16、名前は 11pt の太字、つまみは名前の下）。

struct MixerView: View {
    static let width: CGFloat = 292

    @ObservedObject var mixer: Mixer
    let maxHeight: CGFloat

    var body: some View {
        // 画面に入りきらないときだけスクロールさせる
        ViewThatFits(in: .vertical) {
            list
            ScrollView { list }
        }
        .frame(width: Self.width)
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var list: some View {
        VStack(spacing: 14) {
            SliderRow(
                icon: AppAppearance.mac, name: L.wholeMac, volume: mixer.master.position,
                isMuted: mixer.master.isMuted ?? false, isDimmed: mixer.master.volume == nil,
                canSetVolume: mixer.master.volume != nil, canMute: mixer.master.isMuted != nil,
                setVolume: { mixer.setMasterVolume($0) },
                setMuted: { mixer.setMasterMuted($0) })
            if mixer.permission != .granted {
                message(L.notAllowed)
            } else if mixer.rows.items.isEmpty {
                message(L.nothingPlaying)
            } else {
                ForEach(mixer.rows.items) { row in
                    SliderRow(
                        icon: AppAppearance.icon(of: row.app), name: AppAppearance.name(of: row.app),
                        volume: row.volume, isMuted: row.isMuted, isDimmed: !row.isPlaying,
                        setVolume: { mixer.setVolume($0, for: row.id) },
                        setMuted: { mixer.setMuted($0, for: row.id) })
                }
            }
        }
        .padding(16)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

/// Mac 全体とアプリに共通の1行
private struct SliderRow: View {
    let icon: NSImage
    let name: String
    let volume: Double
    let isMuted: Bool
    let isDimmed: Bool
    var canSetVolume = true
    var canMute = true
    let setVolume: @MainActor @Sendable (Double) -> Void
    let setMuted: @MainActor @Sendable (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityHidden(true)
                Slider(value: Binding(get: { volume }, set: setVolume), in: 0...1)
                    .labelsHidden()
                    .controlSize(.small)
                    .modifier(StandardSlider())
                    .accessibilityLabel(name)
                    .opacity(isMuted ? 0.45 : 1)
                    .disabled(!canSetVolume)
            }
            Button {
                setMuted(!isMuted)
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    // 印が変わっても、スピーカーの位置を動かさない
                    .frame(width: 20, height: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isMuted ? L.unmute(name) : L.mute(name))
            .accessibilityLabel(isMuted ? L.unmute(name) : L.mute(name))
            .disabled(!canMute)
        }
        // まとめてから薄くする。そうしないと、つまみの塗りだけ濃く残る
        .compositingGroup()
        .opacity(isDimmed ? 0.45 : 1)
    }

    private var symbol: String {
        if isMuted { return "speaker.slash.fill" }
        return volume > 0 ? "speaker.wave.2.fill" : "speaker.fill"
    }
}

/// コントロールセンターと同じく、塗りは白で、丸い取っ手を出さない
private struct StandardSlider: ViewModifier {
    func body(content: Content) -> some View {
        // .primary は少し透けていて、手本より暗くなる
        let tinted = content.tint(.white)
        if #available(macOS 26, *) {
            tinted.sliderThumbVisibility(.hidden)
        } else {
            tinted
        }
    }
}

/// 名前とアイコンは描くたびに読みに行かず、覚えておく
@MainActor
enum AppAppearance {
    /// この Mac の機種の絵。枠が黒く、暗い板の上では溶けるので、アプリのアイコンと同じ大きさの白い角丸に載せる
    static let mac = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { area in
        let tile = area.insetBy(dx: 3, dy: 3)
        NSColor(white: 0.95, alpha: 1).setFill()
        NSBezierPath(roundedRect: tile, xRadius: 6, yRadius: 6).fill()
        NSImage(named: NSImage.computerName)?.draw(in: tile.insetBy(dx: 1, dy: 1))
        return true
    }

    private static var names: [String: String] = [:]
    private static var icons: [String: NSImage] = [:]

    static func name(of app: AppIdentity) -> String {
        if let name = names[app.path] { return name }
        let shown = FileManager.default.displayName(atPath: app.path)
        let name = shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown
        names[app.path] = name
        return name
    }

    static func icon(of app: AppIdentity) -> NSImage {
        if let icon = icons[app.path] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: app.path)
        icons[app.path] = icon
        return icon
    }
}
