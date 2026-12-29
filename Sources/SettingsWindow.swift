import AppKit

// 設定ウィンドウ。
//
// 項目が少ないので、素の NSView に積む。

@MainActor
final class SettingsWindowController: NSWindowController {
    private let launchCheckbox = NSButton(checkboxWithTitle: L.launchAtLogin, target: nil, action: nil)
    private let languagePopUp = NSPopUpButton()
    private let messageLabel = NSTextField(labelWithString: "")
    private var onLanguageChange: () -> Void = {}

    convenience init(onLanguageChange: @escaping () -> Void) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 200),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false)
        window.title = L.settingsTitle
        window.isReleasedWhenClosed = false
        self.init(window: window)
        self.onLanguageChange = onLanguageChange
        build()
    }

    private func build() {
        guard let window else { return }

        launchCheckbox.target = self
        launchCheckbox.action = #selector(toggleLaunch)

        messageLabel.textColor = .systemRed
        messageLabel.font = .systemFont(ofSize: 11)
        // 文字が無いときは畳む。空のまま置くと、その行のぶんだけ間延びする
        messageLabel.isHidden = true

        languagePopUp.target = self
        languagePopUp.action = #selector(changeLanguage)
        languagePopUp.addItems(withTitles: Language.allCases.map(\.label))
        languagePopUp.selectItem(at: Language.allCases.firstIndex(of: Settings().language) ?? 0)
        let languageRow = NSStackView(views: [NSTextField(labelWithString: L.language), languagePopUp])
        languageRow.spacing = 12

        let updateButton = NSButton(title: L.checkForUpdates, target: self, action: #selector(checkForUpdates))
        updateButton.bezelStyle = .rounded

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let about = NSTextField(labelWithString: "Mixeen \(version)")
        about.textColor = .secondaryLabelColor
        about.font = .systemFont(ofSize: 11)

        let stack = NSStackView(views: [launchCheckbox, messageLabel, languageRow, updateButton, about])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false

        // 余白は枠との距離として直接指定する。積み上げ側の余白指定は、
        // 窓の幅を中身から決めるときに右側が勘定に入らない
        let margin: CGFloat = 24
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: margin),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: margin),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -margin),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -margin),
        ])
        window.contentView = content
        fit()
    }

    private func fit() {
        guard let window, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        // 項目の幅だけだと題名が切れるので、下限を置く
        let size = content.fittingSize
        window.setContentSize(NSSize(width: max(size.width, 280), height: size.height))
    }

    /// `frame` は言語を変えて作り直す前の窓の枠。左上をそろえて出す
    func show(at frame: NSRect?) {
        // 状態は開くたびに読み直す。システム設定の側で変えられることがあるため
        launchCheckbox.state = Settings.launchesAtLogin ? .on : .off
        report("")
        if let frame {
            window?.setFrameTopLeftPoint(NSPoint(x: frame.minX, y: frame.maxY))
        } else if window?.isVisible == false {
            window?.center()
        }
        NSApp.activate()
        showWindow(nil)
        // 前面化は頼むだけで、断られると窓がほかのアプリの後ろに開く。窓だけは必ず手前に出す
        window?.orderFrontRegardless()
    }

    @objc private func toggleLaunch() {
        do {
            try Settings.setLaunchesAtLogin(launchCheckbox.state == .on)
            report("")
        } catch {
            report(L.launchToggleFailed(error.localizedDescription))
        }
        // 断られたときは、見た目を実際の状態へ戻す
        launchCheckbox.state = Settings.launchesAtLogin ? .on : .off
    }

    private func report(_ text: String) {
        messageLabel.stringValue = text
        messageLabel.isHidden = text.isEmpty
        fit()
    }

    @objc private func checkForUpdates() {
        Updater.shared.checkNow()
    }

    @objc private func changeLanguage() {
        let index = languagePopUp.indexOfSelectedItem
        guard Language.allCases.indices.contains(index) else { return }
        Settings().language = Language.allCases[index]
        onLanguageChange()
    }
}
