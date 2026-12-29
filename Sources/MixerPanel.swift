import AppKit
import Combine
import SwiftUI

// 一覧を載せる板。メニューバーのアイコンの下に出し、外を押すか Esc で閉じる。
//
// NSPopover は使わない。吹き出しの矢印が付き、コントロールセンターの板と形が変わるため。

@MainActor
final class MixerPanel: NSPanel {
    /// メニューバーの下端との間。コントロールセンターと同じ
    private static let gap: CGFloat = 12
    private static let margin: CGFloat = 12
    private static let radius: CGFloat = 24
    /// ガラスの板が自分で描く影のために、窓を板より広く取る。取らないと影が窓の端で切れ、角が四角く見える
    private static let shadowInset: CGFloat = if #available(macOS 26, *) { 40 } else { 0 }

    private let hosting: NSHostingView<MixerView>
    private let mixer: Mixer
    private var monitor: Any?
    private var isClosing = false
    private var changes: AnyCancellable?
    /// 閉じたときの操作の時刻。アイコンを押して閉じた直後に、同じ押し方で開き直すのを防ぐ
    private(set) var closedAt: TimeInterval = 0
    var onClose: () -> Void = {}

    init(mixer: Mixer) {
        self.mixer = mixer
        hosting = NSHostingView(rootView: MixerView(mixer: mixer, maxHeight: 600))
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        // コントロールセンターは、明るい表示でも灰色のガラスに白い文字のまま
        appearance = NSAppearance(named: .darkAqua)
        // ガラスの板は自分で影を描く。窓の影も付けると、角の外側に四角い線が残る
        if #available(macOS 26, *) { hasShadow = false } else { hasShadow = true }
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        hosting.sizingOptions = [.intrinsicContentSize]
        let board = background(hosting)
        let container = NSView()
        board.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(board)
        NSLayoutConstraint.activate([
            board.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.shadowInset),
            board.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.shadowInset),
            board.topAnchor.constraint(equalTo: container.topAnchor, constant: Self.shadowInset),
            board.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Self.shadowInset),
        ])
        contentView = container
        // 変わる直前に知らせが来るので、描き直しが済む次の回で測る
        changes = mixer.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.contentResized() }
        }
    }

    /// 枠なしの窓は、そのままではキー入力を受けない
    override var canBecomeKey: Bool { true }

    private func background(_ content: NSView) -> NSView {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = Self.radius
            glass.contentView = content
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = Self.radius
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true
        content.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            content.topAnchor.constraint(equalTo: effect.topAnchor),
            content.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        return effect
    }

    /// `anchor` はアイコンの枠（画面の座標）
    func show(below anchor: NSRect, on screen: NSScreen) {
        let area = screen.visibleFrame
        let top = min(anchor.minY, area.maxY) - Self.gap
        hosting.rootView = MixerView(mixer: mixer, maxHeight: top - area.minY - Self.margin)
        let size = hosting.fittingSize
        // アイコンの右端にそろえ、画面からはみ出すぶんだけ寄せる
        let x = min(max(anchor.maxX - size.width, area.minX + Self.margin), area.maxX - Self.margin - size.width)
        place(size: size, left: x, top: top)
        makeKeyAndOrderFront(nil)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            // ここは主スレッドで呼ばれる
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// 開いている間に行が増減したら、上端を動かさずに伸び縮みさせる
    private func contentResized() {
        guard isVisible else { return }
        let size = hosting.fittingSize
        let board = frame.insetBy(dx: Self.shadowInset, dy: Self.shadowInset)
        guard size.height != board.height else { return }
        place(size: size, left: board.minX, top: board.maxY)
    }

    private func place(size: NSSize, left: CGFloat, top: CGFloat) {
        let board = NSRect(x: left, y: top - size.height, width: size.width, height: size.height)
        setFrame(board.insetBy(dx: -Self.shadowInset, dy: -Self.shadowInset), display: true)
    }

    /// 影の余白がメニューバーに掛かるので、OS に位置を直させない
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override func close() {
        // 閉じる途中で resignKey が来て、もう一度ここに入る
        guard isVisible, !isClosing else { return }
        isClosing = true
        defer { isClosing = false }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        closedAt = ProcessInfo.processInfo.systemUptime
        super.close()
        onClose()
    }

    override func cancelOperation(_ sender: Any?) { close() }

    /// ほかの窓へ移ったとき。Mission Control やアプリの切り替えもここに来る
    override func resignKey() {
        super.resignKey()
        close()
    }
}
