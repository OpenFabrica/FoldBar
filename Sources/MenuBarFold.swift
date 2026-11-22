import AppKit

/// Holds the temporary layout change for the other apps' menu bar icons.
final class MenuBarFold: NSObject {
    private enum Phase {
        case expanded, folding, folded
    }

    private static let installationHint = "请将折栏放到 /Applications 后重新打开，再折叠菜单栏图标。"
    private static let dividerWidth: CGFloat = 12
    private let indicator: NSStatusItem
    private let state: BarState
    private let showSettings: () -> Void
    private lazy var hotKey = FoldHotKey { [weak self] in self?.toggle() }
    private let native = NativeMenuBarVisibility()
    private let feedback = NSPopover()
    private var toggleItem: NSStatusItem?
    private var dividerItem: NSStatusItem?
    private var phase = Phase.expanded
    private var options = MenuBarFoldOptions()
    private var alwaysDivider: NSStatusItem?
    private var startupAt: TimeInterval?
    private var autoCollapseAt: TimeInterval?
    private var hoverSince: TimeInterval?
    private var pointerAtFold = CGPoint.zero
    private var legacyAlwaysPlaced = false
    private var usingFullMenuBar = false
    private var showingMenu = false

    init(indicator: NSStatusItem, state: BarState, showSettings: @escaping () -> Void) {
        self.indicator = indicator
        self.state = state
        self.showSettings = showSettings
        super.init()
        feedback.behavior = .transient
    }

    static var settingsHint: String {
        if #available(macOS 27, *) {
            if !NativeMenuBarVisibility.isInstalled { return L(installationHint) }
            return L("按住 ⌘ 拖动图标。点击折叠按钮可隐藏其左侧的应用图标，首次使用需授权辅助功能。")
        }
        return L("按住 ⌘ 把要折叠的图标移到分隔线左侧，把折栏图标和折叠按钮留在右侧。")
    }

    func update(startup: Bool = false) {
        guard state.config.foldMenuBar else { return removeItems() }
        let newItems = toggleItem == nil
        let previous = options
        options = state.config.menuBarFold
        if newItems { addItems() }

        if newItems || previous.alwaysHidden != options.alwaysHidden {
            updateAlwaysDivider()
            if !newItems { showExpanded(fullMenuBar: false) }
        } else if previous.hideSeparators != options.hideSeparators {
            showExpanded(fullMenuBar: false)
        }
        if newItems || previous.shortcut != options.shortcut {
            state.foldShortcutUnavailable = !hotKey.set(options.shortcut)
        }
        if previous.fullMenuBar && !options.fullMenuBar { restoreActivationPolicy() }
        if startup {
            startupAt = ProcessInfo.processInfo.systemUptime + 1
        } else if newItems || previous.autoCollapse != options.autoCollapse || previous.delay != options.delay {
            armAutoCollapse()
        }
        render()
    }

    func removeItems() {
        guard let toggleItem else { return }
        native.expand()
        restoreActivationPolicy()
        feedback.performClose(nil)
        _ = hotKey.set(nil)
        state.foldShortcutUnavailable = false
        for item in [alwaysDivider, dividerItem, toggleItem].compactMap({ $0 }) {
            NSStatusBar.system.removeStatusItem(item)
        }
        self.toggleItem = nil
        dividerItem = nil
        alwaysDivider = nil
        startupAt = nil
        autoCollapseAt = nil
        hoverSince = nil
        phase = .expanded
    }

    func screenLayoutChanged() {
        if #available(macOS 27, *) {
            if phase == .folding { showExpanded(fullMenuBar: false) }
        } else {
            render()
        }
    }

    func tick(now: TimeInterval, settingsVisible: Bool) {
        guard toggleItem != nil else { return }
        if let startupAt, now >= startupAt {
            self.startupAt = nil
            if phase == .expanded { collapse(interactive: false) }
        }
        if let autoCollapseAt, phase == .expanded, now >= autoCollapseAt {
            if pointerInMenuBar || settingsVisible || showingMenu || feedback.isShown {
                armAutoCollapse()
            } else {
                collapse(interactive: false)
            }
        }
        guard options.expandOnHover, phase == .folded, pointerInMenuBar, !showingMenu else {
            hoverSince = nil
            return
        }
        if let hoverSince {
            if now - hoverSince >= 0.5 { showExpanded(fullMenuBar: true) }
        } else if NSEvent.mouseLocation != pointerAtFold {
            hoverSince = now
        }
    }

    private var pointerInMenuBar: Bool {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.contains {
            $0.frame.contains(pointer) && pointer.y >= $0.visibleFrame.maxY
        }
    }

    private func armAutoCollapse() {
        let delay = options.delay.isFinite ? max(0.5, options.delay) : 5
        autoCollapseAt = options.autoCollapse && phase == .expanded
            ? ProcessInfo.processInfo.systemUptime + delay : nil
    }

    private func addItems() {
        let bar = NSStatusBar.system
        let toggle = bar.statusItem(withLength: NSStatusItem.squareLength)
        toggle.autosaveName = "FoldBar.MenuBarToggle"
        toggle.button?.target = self
        toggle.button?.action = #selector(toggleAction(_:))
        toggle.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        toggle.isVisible = true
        toggleItem = toggle
        if #unavailable(macOS 27) {
            let divider = bar.statusItem(withLength: Self.dividerWidth)
            divider.autosaveName = "FoldBar.MenuBarDivider"
            divider.isVisible = true
            divider.button?.target = self
            divider.button?.action = #selector(showMenu(_:))
            dividerItem = divider
        }
    }

    private func updateAlwaysDivider() {
        if options.alwaysHidden && alwaysDivider == nil {
            let item = NSStatusBar.system.statusItem(withLength: Self.dividerWidth)
            item.autosaveName = "FoldBar.AlwaysHiddenDivider"
            item.isVisible = true
            alwaysDivider = item
        } else if !options.alwaysHidden, let item = alwaysDivider {
            NSStatusBar.system.removeStatusItem(item)
            alwaysDivider = nil
            legacyAlwaysPlaced = false
        }
    }

    @objc private func toggleAction(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.modifierFlags.contains(.command) == true { return }
        feedback.performClose(nil)
        if event?.modifierFlags.contains(.option) == true {
            startupAt = nil
            if !options.hideSeparators, options.alwaysHidden, let dividerItem, phase == .expanded {
                legacyAlwaysPlaced = frame(of: dividerItem.button).flatMap(validAlwaysDivider(before:)) != nil
                guard legacyAlwaysPlaced else {
                    return showFeedback("请把始终隐藏区的分隔线拖到普通折叠区左侧。")
                }
            }
            state.config.menuBarFold.hideSeparators.toggle()
        } else if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu(sender)
        } else {
            toggle()
        }
    }

    private func toggle() {
        startupAt = nil
        if phase == .expanded { collapse(interactive: true) }
        else { showExpanded(fullMenuBar: true) }
    }

    @objc private func showMenu(_ sender: NSStatusBarButton) {
        guard NSApp.currentEvent?.modifierFlags.contains(.command) != true else { return }
        let menu = NSMenu()
        let settings = menu.addItem(withTitle: L("折栏设置"), action: #selector(openSettings), keyEquivalent: ",")
        let autoTitle = options.autoCollapse ? L("关闭菜单栏自动收起") : L("启用菜单栏自动收起")
        let auto = menu.addItem(withTitle: autoTitle, action: #selector(toggleAutoCollapse), keyEquivalent: "t")
        settings.target = self
        auto.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L("退出"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        showingMenu = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY - 4), in: sender)
        showingMenu = false
    }

    @objc private func openSettings() { showSettings() }

    @objc private func toggleAutoCollapse() { state.config.menuBarFold.autoCollapse.toggle() }

    private func collapse(interactive: Bool) {
        autoCollapseAt = nil
        if #available(macOS 27, *) {
            applyNative(.folded, interactive: interactive)
        } else if let divider = frame(of: dividerItem?.button),
                  let toggle = frame(of: toggleItem?.button), let metrics = frame(of: indicator.button),
                  divider.maxX <= min(toggle.minX, metrics.minX),
                  NSScreen.screens.contains(where: { screen in
                      [divider, toggle, metrics].allSatisfy { isOnScreen($0, screen) }
                  }) {
            if !options.hideSeparators || !legacyAlwaysPlaced {
                legacyAlwaysPlaced = validAlwaysDivider(before: divider) != nil
            }
            didFold()
        } else if interactive {
            showFeedback("请按住 ⌘，把分隔线拖到折叠按钮和折栏图标左侧，再点击折叠按钮。")
        }
    }

    @discardableResult
    private func applyNative(_ mode: NativeMenuBarVisibility.Restriction, interactive: Bool) -> Bool {
        guard NativeMenuBarVisibility.isInstalled else {
            if interactive { showFeedback(Self.installationHint) }
            return false
        }
        guard NativeMenuBarVisibility.isAvailable else {
            if interactive { showFeedback("当前 macOS 无法折叠其他菜单栏图标。") }
            return false
        }
        guard NativeMenuBarVisibility.isAuthorized else {
            if interactive {
                NativeMenuBarVisibility.requestAuthorization()
                showFeedback("请在「系统设置 → 隐私与安全性 → 辅助功能」允许折栏，然后再点一次。")
            }
            return false
        }
        guard let boundary = frame(of: toggleItem?.button),
              let screen = NSScreen.screens.first(where: { isOnScreen(boundary, $0) }) else {
            if interactive { showFeedback("折叠按钮的位置暂不可用，请再试一次。") }
            return false
        }
        let always = validAlwaysDivider(before: boundary)
        if mode == .alwaysHidden && phase == .expanded && always == nil {
            if interactive { showFeedback("请把始终隐藏区的分隔线拖到普通折叠区左侧。") }
            return false
        }
        phase = .folding
        render()
        native.apply(mode, at: boundary, alwaysHidden: always, on: screen) { [weak self] result in
            guard let self, phase == .folding else { return }
            switch result {
            case .success(true) where mode == .folded:
                didFold()
            case .success(let changed):
                phase = .expanded
                if mode == .folded && !changed && interactive {
                    showFeedback("按住 ⌘，把要折叠的应用图标拖到按钮左侧，再点击按钮。")
                }
                if mode == .alwaysHidden { armAutoCollapse() }
                render()
            case .failure:
                phase = .expanded
                render()
                if interactive { showFeedback("暂时无法折叠菜单栏图标，请再试一次。") }
            }
        }
        return true
    }

    private func didFold() {
        phase = .folded
        autoCollapseAt = nil
        hoverSince = nil
        pointerAtFold = NSEvent.mouseLocation
        restoreActivationPolicy()
        render()
    }

    private func showExpanded(fullMenuBar: Bool) {
        feedback.performClose(nil)
        if fullMenuBar && options.fullMenuBar && !usingFullMenuBar {
            usingFullMenuBar = NSApp.setActivationPolicy(.regular)
            if usingFullMenuBar { NSApp.activate() }
        }
        if #available(macOS 27, *), options.alwaysHidden, options.hideSeparators,
           applyNative(.alwaysHidden, interactive: fullMenuBar || phase == .expanded) { return }
        native.expand()
        phase = .expanded
        armAutoCollapse()
        render()
    }

    private func restoreActivationPolicy() {
        guard usingFullMenuBar else { return }
        usingFullMenuBar = false
        NSApp.setActivationPolicy(.accessory)
        NSApp.deactivate()
    }

    private func validAlwaysDivider(before boundary: CGRect) -> CGRect? {
        guard let always = frame(of: alwaysDivider?.button),
              always.maxX <= boundary.minX,
              abs(always.midY - boundary.midY) < boundary.height / 2 else { return nil }
        return always
    }

    private func render() {
        guard let button = toggleItem?.button else { return }
        let symbol: String
        let text: String
        switch phase {
        case .expanded: (symbol, text) = ("chevron.left.2", L("折叠其他菜单栏图标"))
        case .folding: (symbol, text) = ("hourglass", L("取消折叠菜单栏图标"))
        case .folded: (symbol, text) = ("chevron.right.2", L("展开其他菜单栏图标"))
        }
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)
        button.toolTip = text
        button.setAccessibilityLabel(text)

        let wide = min((NSScreen.screens.map(\.frame.width).max() ?? 1728) * 2, 10_000)
        if let dividerItem {
            dividerItem.length = phase == .folded ? wide : Self.dividerWidth
            dividerItem.button?.title = phase == .folded || options.hideSeparators ? "" : "|"
            dividerItem.button?.appearsDisabled = phase == .folded
            dividerItem.button?.setAccessibilityLabel(L("菜单栏折叠分隔线"))
        }
        if let alwaysDivider {
            if #available(macOS 27, *), phase == .folded {
                alwaysDivider.length = 0
            } else if dividerItem != nil && options.hideSeparators && legacyAlwaysPlaced {
                alwaysDivider.length = wide
            } else {
                alwaysDivider.length = Self.dividerWidth
            }
            alwaysDivider.button?.title = phase == .folded || options.hideSeparators ? "" : "¦"
            alwaysDivider.button?.setAccessibilityLabel(L("始终隐藏区分隔线"))
        }
    }

    private func frame(of button: NSStatusBarButton?) -> CGRect? {
        guard let button, let window = button.window else { return nil }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        return frame.isEmpty ? nil : frame
    }

    private func isOnScreen(_ frame: CGRect, _ screen: NSScreen) -> Bool {
        screen.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    private func showFeedback(_ key: String) {
        guard let button = toggleItem?.button, button.window != nil else { return }
        let label = NSTextField(wrappingLabelWithString: L(key))
        let view = NSView()
        let bounds = CGRect(x: 0, y: 0, width: 250, height: 200)
        let height = ceil(label.cell?.cellSize(forBounds: bounds).height ?? 60)
        label.frame = CGRect(x: 14, y: 12, width: bounds.width, height: height)
        view.frame.size = NSSize(width: 278, height: label.frame.height + 24)
        view.addSubview(label)
        let controller = NSViewController()
        controller.view = view
        feedback.contentViewController = controller
        feedback.contentSize = view.frame.size
        feedback.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}
