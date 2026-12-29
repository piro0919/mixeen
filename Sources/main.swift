import AppKit

@main
enum Mixeen {
    static func main() {
        let arguments = CommandLine.arguments
        // 画面を出さずに計算だけ確かめる口。直したあとはこれを通す
        if arguments.contains("--selftest") { exit(SelfTest.run()) }
        // 音を扱っているアプリの一覧。表示がおかしいときはまずこれを見る
        if arguments.contains("--probe") {
            Probe.list()
            exit(0)
        }
        if let index = arguments.firstIndex(of: "--tap"), arguments.count > index + 3 {
            exit(
                Probe.tap(
                    key: arguments[index + 1], volume: Double(arguments[index + 2]) ?? 100,
                    seconds: Double(arguments[index + 3]) ?? 5,
                    deviceName: arguments.count > index + 4 ? arguments[index + 4] : nil))
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: MixerPanel!
    private var mixer: Mixer!
    private var isShowingMenu = false
    private var settingsWindow: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 見た目を確かめる口。音には触らず、作り物の行を並べて開く
        let demo = CommandLine.arguments.firstIndex(of: "--demo").map { CommandLine.arguments[($0 + 1)...] }
        mixer = Mixer(demo: demo.map(Array.init))
        panel = MixerPanel(mixer: mixer)
        panel.onClose = { [weak self] in self?.panelClosed() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: "Mixeen")
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        if #available(macOS 27, *) { statusItem.expandedInterfaceDelegate = self }

        mixer.start()
        // --open はアイコンを押さずに本物の一覧を開く口
        if demo != nil || CommandLine.arguments.contains("--open") {
            // アイコンの位置が決まるのを待つ
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.togglePanel() }
        }
        // メニューを押さずに設定ウィンドウを出す口。見た目を確かめるときに使う
        if CommandLine.arguments.contains("--settings") { showSettings() }

        // 更新の確認は起動時に1回だけ。見つかったときだけ画面が出る
        if demo == nil { Updater.shared.checkQuietly() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        mixer.stop()
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            // 押した処理の途中で出すと、閉じたあとの最初の Esc やクリックが効かなくなる。
            // DispatchQueue.main に積むと、メニューが開いている間ほかの処理が止まるので使わない
            perform(#selector(showMenu), with: nil, afterDelay: 0)
        } else {
            togglePanel()
        }
    }

    private func togglePanel() {
        if panel.isVisible {
            panel.close()
            return
        }
        // アイコンを押すと、先に「外を押した」として閉じている。続けて開き直さない
        guard ProcessInfo.processInfo.systemUptime - panel.closedAt > 0.2 else { return }
        openPanel()
        // macOS 27 でここまで来るのは、補助機能から押されたときと、起動時に自分で開くときだけ。
        // 押している処理が終わると色が戻るので、その後に付ける
        DispatchQueue.main.async { if self.panel.isVisible { self.statusItem.button?.highlight(true) } }
    }

    private func openPanel() {
        guard let button = statusItem.button, let screen = button.window?.screen ?? NSScreen.main else { return }
        mixer.refreshPermission()
        panel.show(below: anchor(of: button, on: screen), on: screen)
    }

    private func panelClosed() {
        if #available(macOS 27, *) { statusItem.expandedInterfaceSession?.cancel() }
        statusItem.button?.highlight(false)
    }

    /// アイコンの枠。メニューバーを整理するアプリに隠されていると、枠が画面の下のほうになる。
    /// そのときはメニューバーの右端とみなす
    private func anchor(of button: NSStatusBarButton, on screen: NSScreen) -> NSRect {
        let bar = NSRect(x: screen.frame.maxX, y: screen.visibleFrame.maxY, width: 0, height: 0)
        guard let window = button.window else { return bar }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        // メニューバーを自動で隠す設定では visibleFrame が画面の上端まで広がるので、画面の上端から測る
        return frame.minY > screen.frame.maxY - 60 ? frame : bar
    }

    // MARK: - 右クリック

    @objc private func showMenu() {
        panel.close()
        let menu = NSMenu()
        menu.addItem(withTitle: L.settings, action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        // 付けたままにすると、左クリックでもメニューが出る
        statusItem.menu = menu
        isShowingMenu = true
        statusItem.button?.performClick(nil)
        isShowingMenu = false
        statusItem.menu = nil
    }

    @objc private func showSettings() {
        openSettings(at: nil)
    }

    private func openSettings(at frame: NSRect?) {
        let controller =
            settingsWindow
            ?? SettingsWindowController(onLanguageChange: { [weak self] in
                // 文字列は組み立てるときに焼き込まれるので、窓ごと作り直す
                let frame = self?.settingsWindow?.window?.frame
                self?.settingsWindow?.close()
                self?.settingsWindow = nil
                self?.openSettings(at: frame)
            })
        settingsWindow = controller
        controller.show(at: frame)
    }
}

// macOS 27 からは、開閉を OS に任せる。自分で `highlight(true)` を呼んでも、離したときに消されて付け直せない
@available(macOS 27, *)
extension AppDelegate: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        // メニューを出しているときにも呼ばれる
        guard !isShowingMenu, !panel.isVisible else { return }
        openPanel()
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        panel.close()
    }
}
