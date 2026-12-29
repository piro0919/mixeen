import AppKit
import SwiftUI

// 一覧の中身。寸法は macOS 27 のコントロールセンターの「サウンド」に合わせる
// （幅 292、左右の余白 16、名前は 11pt の太字、つまみは名前の下）。

struct MixerView: View {
    static let width: CGFloat = 292

    @ObservedObject var mixer: Mixer
    let maxHeight: CGFloat

    var body: some View {
        Group {
            if mixer.permission != .granted {
                message(L.notAllowed)
            } else if mixer.rows.items.isEmpty {
                message(L.nothingPlaying)
            } else {
                // 画面に入りきらないときだけスクロールさせる
                ViewThatFits(in: .vertical) {
                    list
                    ScrollView { list }
                }
            }
        }
        .frame(width: Self.width)
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var list: some View {
        VStack(spacing: 14) {
            ForEach(mixer.rows.items) { row in
                RowView(
                    row: row, setVolume: { mixer.setVolume($0, for: row.id) },
                    setMuted: { mixer.setMuted($0, for: row.id) })
            }
        }
        .padding(16)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(16)
    }
}

private struct RowView: View {
    let row: Row
    let setVolume: @MainActor @Sendable (Double) -> Void
    let setMuted: @MainActor @Sendable (Bool) -> Void

    var body: some View {
        let name = AppAppearance.name(of: row.app)
        HStack(spacing: 10) {
            Image(nsImage: AppAppearance.icon(of: row.app))
                .resizable()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityHidden(true)
                Slider(value: Binding(get: { row.volume }, set: setVolume), in: 0...1)
                    .labelsHidden()
                    .controlSize(.small)
                    .modifier(StandardSlider())
                    .accessibilityLabel(name)
                    .opacity(row.isMuted ? 0.45 : 1)
            }
            Button {
                setMuted(!row.isMuted)
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    // 印が変わっても、スピーカーの位置を動かさない
                    .frame(width: 20, height: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(row.isMuted ? L.unmute(name) : L.mute(name))
            .accessibilityLabel(row.isMuted ? L.unmute(name) : L.mute(name))
        }
        // まとめてから薄くする。そうしないと、つまみの塗りだけ濃く残る
        .compositingGroup()
        .opacity(row.isPlaying ? 1 : 0.45)
    }

    private var symbol: String {
        if row.isMuted { return "speaker.slash.fill" }
        return row.volume > 0 ? "speaker.wave.2.fill" : "speaker.fill"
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
