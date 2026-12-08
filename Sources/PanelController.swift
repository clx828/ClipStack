import AppKit
import Carbon.HIToolbox
import ApplicationServices

/// 无边框浮动面板；默认 NSPanel 无法成为 key window，必须重写 canBecomeKey
final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class FilterChipButton: NSButton {
    var isSelectedFilter = false {
        didSet { refreshAppearance() }
    }

    init(title: String, tag: Int, target: AnyObject, action: Selector) {
        super.init(frame: .zero)
        self.title = title
        self.tag = tag
        self.target = target
        self.action = action
        isBordered = false
        focusRingType = .default
        wantsLayer = true
        layer?.cornerRadius = 14
        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    private func refreshAppearance() {
        // Use opaque semantic colors: translucent label colors lose contrast on the
        // panel's vibrancy background and can become nearly black-on-charcoal.
        let foreground = isSelectedFilter ? NSColor.selectedControlTextColor : NSColor.labelColor
        let background = isSelectedFilter ? NSColor.controlAccentColor : NSColor.controlBackgroundColor
        layer?.backgroundColor = background.cgColor
        layer?.borderWidth = isSelectedFilter ? 0 : 1
        layer?.borderColor = isSelectedFilter ? NSColor.controlAccentColor.cgColor : NSColor.separatorColor.cgColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: foreground,
        ])
    }
}

/// Win+V 风格的剪贴板历史面板：搜索框 + 记录列表 + 底部工具栏
final class PanelController: NSObject {
    private enum ContentFilter: Int, CaseIterable {
        case all = 0
        case text = 1
        case images = 2
        case links = 3
        case files = 4
        case favorites = 5

        var title: String {
            switch self {
            case .all: return "全部"
            case .text: return "文本"
            case .images: return "图片"
            case .links: return "链接"
            case .files: return "文件"
            case .favorites: return "收藏"
            }
        }
    }

    private enum Layout {
        static let panelWidth: CGFloat = 560
        static let panelHeight: CGFloat = 460
        static let rowHeight: CGFloat = 56
    }

    private let store: ClipboardStore
    private let panel: Panel
    private let searchField = NSSearchField()
    private let filterStack = NSStackView()
    private var filterButtons: [ContentFilter: FilterChipButton] = [:]
    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(wrappingLabelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private var displayItems: [ClipboardItem] = []
    private var keyMonitor: Any?
    private var targetApplication: NSRunningApplication?
    private var lastExternalApplication: NSRunningApplication?
    private var appActivationObserver: NSObjectProtocol?
    private var contentFilter = ContentFilter.all
    private var didOpenAccessibilitySettings = false

    /// 用户在面板中选中条目时回调（由 AppDelegate 写回剪贴板）
    var onCopy: ((ClipboardItem) -> Void)?

    init(store: ClipboardStore) {
        self.store = store
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: Layout.panelWidth, height: Layout.panelHeight),
                      styleMask: [.borderless, .nonactivatingPanel],
                      backing: .buffered, defer: true)
        super.init()
        configurePanel()
        installKeyMonitor()
        rememberExternalApplications()
        store.addListener { [weak self] in self?.refresh() }
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let appActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(appActivationObserver)
        }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if panel.isVisible { hide() } else { show() }
    }

    // MARK: - 显示 / 隐藏

    func show() {
        guard !panel.isVisible else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication
        if let frontmost, frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            targetApplication = frontmost
        } else {
            targetApplication = lastExternalApplication
        }
        searchField.stringValue = ""
        refresh()
        positionPanel()
        panel.alphaValue = 0
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        _ = panel.makeFirstResponder(searchField)
        if !displayItems.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView.scrollRowToVisible(0)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [panel] in
            panel.orderOut(nil)
        })
    }

    private func positionPanel() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        let y = visible.midY - size.height / 2 + visible.height * 0.05
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - UI 构建

    private func configurePanel() {
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // Clip the vibrancy view inside a rounded host. Masking the effect view alone
        // can leave the window's rectangular shadow/material visible on some macOS builds.
        let roundedHost = NSView(frame: NSRect(origin: .zero, size: panel.frame.size))
        roundedHost.wantsLayer = true
        roundedHost.layer?.cornerRadius = 14
        roundedHost.layer?.masksToBounds = true
        roundedHost.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = roundedHost

        let effect = NSVisualEffectView(frame: roundedHost.bounds)
        effect.autoresizingMask = NSView.AutoresizingMask([.width, .height])
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 0
        roundedHost.addSubview(effect)

        searchField.placeholderString = "搜索剪贴板内容"
        searchField.delegate = self
        effect.addSubview(searchField)

        filterStack.orientation = .horizontal
        filterStack.alignment = .centerY
        filterStack.distribution = .fill
        filterStack.spacing = 8
        for filter in ContentFilter.allCases {
            let button = FilterChipButton(title: filter.title, tag: filter.rawValue,
                                          target: self, action: #selector(filterChanged(_:)))
            button.widthAnchor.constraint(equalToConstant: 56).isActive = true
            button.heightAnchor.constraint(equalToConstant: 28).isActive = true
            filterButtons[filter] = button
            filterStack.addArrangedSubview(button)
        }
        effect.addSubview(filterStack)
        updateFilterButtonStyles()

        let separator = NSBox()
        separator.boxType = .separator
        effect.addSubview(separator)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = Layout.rowHeight
        tableView.style = .sourceList
        tableView.backgroundColor = .clear
        tableView.allowsMultipleSelection = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(rowClicked(_:))
        tableView.menu = makeContextMenu()

        let scroll = NSScrollView()
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        effect.addSubview(scroll)

        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        effect.addSubview(emptyLabel)

        let clearButton = NSButton(title: "清空未置顶", target: self, action: #selector(clearAllClicked(_:)))
        clearButton.bezelStyle = .rounded
        clearButton.controlSize = .small
        clearButton.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        effect.addSubview(clearButton)

        let hintLabel = NSTextField(labelWithString: "↑↓ 选择 · ⏎ 粘贴 · ⌘⌫ 删除 · Esc 关闭")
        hintLabel.font = NSFont.systemFont(ofSize: 10)
        hintLabel.textColor = .tertiaryLabelColor
        effect.addSubview(hintLabel)

        countLabel.font = NSFont.systemFont(ofSize: 10)
        countLabel.textColor = .tertiaryLabelColor
        countLabel.alignment = .right
        effect.addSubview(countLabel)

        for view in [searchField, filterStack, separator, scroll, emptyLabel, clearButton, hintLabel, countLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: effect.topAnchor, constant: 12),
            searchField.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 14),
            searchField.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -14),
            searchField.heightAnchor.constraint(equalToConstant: 30),

            filterStack.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            filterStack.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 14),
            filterStack.trailingAnchor.constraint(lessThanOrEqualTo: effect.trailingAnchor, constant: -14),
            filterStack.heightAnchor.constraint(equalToConstant: 30),

            separator.topAnchor.constraint(equalTo: filterStack.bottomAnchor, constant: 8),
            separator.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 14),
            separator.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -14),

            scroll.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 8),
            scroll.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -8),
            scroll.bottomAnchor.constraint(equalTo: clearButton.topAnchor, constant: -8),

            emptyLabel.centerXAnchor.constraint(equalTo: effect.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: effect.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: effect.trailingAnchor, constant: -24),

            clearButton.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 14),
            clearButton.bottomAnchor.constraint(equalTo: effect.bottomAnchor, constant: -10),

            hintLabel.centerXAnchor.constraint(equalTo: effect.centerXAnchor),
            hintLabel.centerYAnchor.constraint(equalTo: clearButton.centerYAnchor),

            countLabel.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -14),
            countLabel.centerYAnchor.constraint(equalTo: clearButton.centerYAnchor),
        ])
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        return menu
    }

    // MARK: - 键盘操作

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible, self.panel.isKeyWindow else { return event }
            return self.handleKeyDown(event)
        }
    }

    private func rememberExternalApplications() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ownPID {
            lastExternalApplication = frontmost
        }
        appActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  application.processIdentifier != ownPID else { return }
            self?.lastExternalApplication = application
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch event.keyCode {
        case UInt16(kVK_Escape):
            hide()
            return nil
        case UInt16(kVK_DownArrow):
            moveSelection(1)
            return nil
        case UInt16(kVK_UpArrow):
            moveSelection(-1)
            return nil
        case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter):
            copySelected()
            return nil
        case UInt16(kVK_Delete):
            if flags.contains(.command) {
                deleteSelected()
                return nil
            }
            return event
        case UInt16(kVK_ANSI_F):
            if flags == .command {
                _ = panel.makeFirstResponder(searchField)
                searchField.currentEditor()?.selectAll(nil)
                return nil
            }
            return event
        default:
            return event
        }
    }

    private func moveSelection(_ delta: Int) {
        guard !displayItems.isEmpty else { return }
        let current = tableView.selectedRow
        let next: Int
        if current < 0 {
            next = delta > 0 ? 0 : displayItems.count - 1
        } else {
            next = min(max(current + delta, 0), displayItems.count - 1)
        }
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
    }

    private func copySelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < displayItems.count else { return }
        copyToPasteboard(displayItems[row])
    }

    private func deleteSelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < displayItems.count else { return }
        let id = displayItems[row].id
        store.delete(id: id)
        if !displayItems.isEmpty {
            let next = min(row, displayItems.count - 1)
            tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
            tableView.scrollRowToVisible(next)
        }
    }

    private func copyToPasteboard(_ item: ClipboardItem) {
        onCopy?(item)
        store.touch(id: item.id)
        hide()
        pasteIntoPreviousApplication()
    }

    /// Restore the app that had focus before the panel opened, then send the standard paste shortcut.
    private func pasteIntoPreviousApplication() {
        guard let targetApplication else { return }
        let trusted = AXIsProcessTrustedWithOptions([
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ] as CFDictionary)
        guard trusted else {
            // macOS never permits an app to grant Accessibility to itself. Ask through
            // the system API, then take the user directly to the one approval screen.
            if !didOpenAccessibilitySettings,
               let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                didOpenAccessibilitySettings = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    NSWorkspace.shared.open(settingsURL)
                }
            }
            targetApplication.activate(options: [])
            return
        }

        targetApplication.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.sendPaste(to: targetApplication, attemptsRemaining: 20)
        }
    }

    private func sendPaste(to target: NSRunningApplication, attemptsRemaining: Int) {
        guard target.isActive else {
            if attemptsRemaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    self?.sendPaste(to: target, attemptsRemaining: attemptsRemaining - 1)
                }
            }
            return
        }

        // Target the event to the restored app instead of broadcasting to whichever
        // process happens to be frontmost while the panel's close animation completes.
        if let source = CGEventSource(stateID: .hidSystemState),
           let keyDown = CGEvent(keyboardEventSource: source, virtualKey: UInt16(kVK_ANSI_V), keyDown: true),
           let keyUp = CGEvent(keyboardEventSource: source, virtualKey: UInt16(kVK_ANSI_V), keyDown: false) {
            keyDown.flags = .maskCommand
            keyUp.flags = .maskCommand
            keyDown.postToPid(target.processIdentifier)
            keyUp.postToPid(target.processIdentifier)
        }
    }

    // MARK: - 数据刷新

    private func refresh() {
        let allMatching = store.displayed(searching: searchField.stringValue)
        switch contentFilter {
        case .all:
            displayItems = allMatching
        case .text:
            displayItems = allMatching.filter { !$0.isImage && !$0.isFile && !$0.isLink }
        case .images:
            displayItems = allMatching.filter(\.hasImagePreview)
        case .links:
            displayItems = allMatching.filter(\.isLink)
        case .files:
            displayItems = allMatching.filter(\.isFile)
        case .favorites:
            displayItems = allMatching.filter(\.pinned)
        }
        tableView.reloadData()
        countLabel.stringValue = "\(displayItems.count) / \(store.count) 条"
        if store.count == 0 {
            emptyLabel.stringValue = "暂无剪贴板内容\n复制文字或图片后，会自动出现在这里"
        } else if displayItems.isEmpty {
            emptyLabel.stringValue = searchField.stringValue.isEmpty
                ? "暂无\(contentFilter.title)记录"
                : "没有匹配的剪贴板内容"
        } else {
            emptyLabel.stringValue = ""
        }
        emptyLabel.isHidden = !displayItems.isEmpty
    }

    // MARK: - 动作

    @objc private func rowClicked(_ sender: NSTableView) {
        let row = sender.clickedRow
        guard row >= 0, row < displayItems.count else { return }
        copyToPasteboard(displayItems[row])
    }

    @objc private func filterChanged(_ sender: NSButton) {
        contentFilter = ContentFilter(rawValue: sender.tag) ?? .all
        updateFilterButtonStyles()
        refresh()
    }

    private func updateFilterButtonStyles() {
        for (filter, button) in filterButtons {
            button.isSelectedFilter = filter == contentFilter
        }
    }

    @objc private func clearAllClicked(_ sender: NSButton) {
        confirmClear()
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = "清空未置顶记录？"
        alert.informativeText = "所有未置顶的剪贴板记录将被删除，置顶条目会保留。"
        alert.addButton(withTitle: "清空")
        alert.addButton(withTitle: "取消")
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn {
            store.clearAll()
        }
    }

    @objc private func pinClicked(_ sender: NSMenuItem) {
        guard let uuid = sender.representedObject as? NSUUID else { return }
        store.togglePin(id: uuid as UUID)
    }

    @objc private func deleteClicked(_ sender: NSMenuItem) {
        guard let uuid = sender.representedObject as? NSUUID else { return }
        store.delete(id: uuid as UUID)
    }
}

// MARK: - 窗口 / 搜索框 / 列表

extension PanelController: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        hide()
    }
}

extension PanelController: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        refresh()
    }
}

extension PanelController: NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int {
        displayItems.count
    }
}

extension PanelController: NSTableViewDelegate {
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("ItemCellView")
        let cell = (tableView.makeView(withIdentifier: identifier, owner: self) as? ItemCellView)
            ?? ItemCellView(frame: .zero)
        cell.identifier = identifier
        cell.onTogglePin = { [weak self] id in self?.store.togglePin(id: id) }
        cell.configure(with: displayItems[row])
        return cell
    }
}

// MARK: - 右键菜单

extension PanelController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let row = tableView.clickedRow
        guard row >= 0, row < displayItems.count else {
            let placeholder = NSMenuItem(title: "右键点击某条记录进行操作", action: nil, keyEquivalent: "")
            placeholder.isEnabled = false
            menu.addItem(placeholder)
            return
        }
        let item = displayItems[row]
        let pin = NSMenuItem(title: item.pinned ? "取消收藏" : "添加收藏",
                             action: #selector(pinClicked(_:)), keyEquivalent: "")
        pin.target = self
        pin.representedObject = NSUUID(uuidString: item.id.uuidString)
        let delete = NSMenuItem(title: "删除此条",
                                action: #selector(deleteClicked(_:)), keyEquivalent: "")
        delete.target = self
        delete.representedObject = NSUUID(uuidString: item.id.uuidString)
        let clear = NSMenuItem(title: "清空未置顶记录…",
                               action: #selector(clearAllClicked(_:)), keyEquivalent: "")
        clear.target = self
        menu.addItem(pin)
        menu.addItem(delete)
        menu.addItem(.separator())
        menu.addItem(clear)
    }
}
