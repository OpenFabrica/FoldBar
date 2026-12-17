import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let state = BarState()
    let updater = AppUpdate()
    private let strip = StatusStrip()
    private let popover = NSPopover()
    private lazy var overflow = OverflowStrip()
    private var hoverAnchor = CGRect.null
    private var usesOverflow = false
    private let monitor = Monitor()
    private let samplingQueue = DispatchQueue(label: "local.foldbar.metrics", qos: .utility)
    private var sampling = false
    private lazy var item = NSStatusBar.system.statusItem(withLength: 28)
    private lazy var menuBarFold = MenuBarFold(indicator: item, state: state) { [weak self] in self?.showSettings() }
    private var expansionRequested = false
    private var hoverRegion = HoverRegion()
    private var lastInside: TimeInterval = 0
    private var launchTime = ProcessInfo.processInfo.systemUptime
    private var hoverPopover = false
    private var pinned = false
    private var didDismissInside = false
    private var hoverTimer: Timer?
    private var timer: Timer?
    private var targetWidth: CGFloat = 0
    private var lastExpanded = false
    private var moment: Moment?
    private var momentUntil: TimeInterval = 0
    private var lastLanguage = AppLanguage.system
    private var subscriptions: Set<AnyCancellable> = []
    private var settingsWindow: NSWindow?
    private var guide: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(statusAction)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.addSubview(strip)
        strip.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            strip.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            strip.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])
        strip.choose = { [weak self] metric in self?.click(metric) }
        overflow.strip.choose = { [weak self] metric in self?.openPanel(metric, hoverOnly: false) }
        overflow.strip.secondaryClick = { [weak self] in self?.rightClick() }
        strip.secondaryClick = { [weak self] in self?.rightClick() }
        popover.behavior = .transient
        popover.delegate = self
        let hosting = NSHostingController(rootView: Panel(
            state: state,
            settings: { [weak self] in self?.showSettings() },
            quit: { NSApp.terminate(nil) },
            onHeightChange: { [weak self] height in self?.updatePopoverHeight(height) }
        ))
        hosting.sizingOptions = []
        popover.contentViewController = hosting
        popover.contentSize = NSSize(width: 336, height: estimatedPanelHeight(for: nil))
        lastLanguage = state.config.language
        state.$config.dropFirst().sink { [weak self] next in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.hoverPopover && next.hover != .overview { self.popover.performClose(nil) }
                if next.language != self.lastLanguage {
                    self.lastLanguage = next.language
                    self.settingsWindow?.title = L("折栏设置")
                    self.guide?.title = L("欢迎使用折栏")
                    self.samplingQueue.async { [monitor = self.monitor] in monitor.invalidateCache() }
                    self.sample()
                }
                self.menuBarFold.update()
                self.updateHover()
                self.render()
            }
        }.store(in: &subscriptions)
        state.$previewMoment.compactMap { $0 }.sink { [weak self] sample in
            DispatchQueue.main.async {
                guard let self else { return }
                self.moment = sample
                self.momentUntil = ProcessInfo.processInfo.systemUptime + 2.8
                self.state.previewMoment = nil
                self.render()
                self.strip.pulseMoment()
            }
        }.store(in: &subscriptions)
        menuBarFold.update(startup: true)
        render()
        sample()
        UpdateInstall.removePrevious()
        updater.prompt = { [weak self] version in self?.offerUpdate(version) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.updater.check(interactive: false)
        }
        let hover = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in self?.updateHover() }
        hover.tolerance = 0.02
        RunLoop.main.add(hover, forMode: .common)
        hoverTimer = hover
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.sample() }
        timer?.tolerance = 0.3
        if state.config.foldMenuBar && state.config.menuBarFold.showSettingsOnLaunch {
            DispatchQueue.main.async { self.showSettings() }
        } else if !state.defaults.bool(forKey: "shownWelcome") {
            state.defaults.set(true, forKey: "shownWelcome")
            DispatchQueue.main.async { self.showWelcome() }
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        menuBarFold.screenLayoutChanged()
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuBarFold.removeItems()
    }

    private func updateHover() {
        let now = ProcessInfo.processInfo.systemUptime
        menuBarFold.tick(now: now, settingsVisible: settingsWindow?.isVisible == true || guide?.isVisible == true)
        guard let button = item.button, let window = button.window else { return }
        let here = NSEvent.mouseLocation
        let bounds = window.convertToScreen(button.convert(button.bounds, to: nil))
        let inside = bounds.contains(here) && item.isVisible
        let overPanel = (popover.isShown && popover.contentViewController?.view.window?.frame.contains(here) == true)
            || overflow.frame.insetBy(dx: 0, dy: -3).contains(here)
        if inside || overPanel { lastInside = now }
        if !inside { didDismissInside = false }
        let hover = hoverRegion.update(pointer: here, item: item.isVisible ? bounds : .null,
                                      overPanel: overPanel, pinned: pinned, now: now,
                                      openDelay: state.config.hoverDelay, closeDelay: state.config.closeDelay)
        let expanded = state.config.alwaysExpanded || (hover && state.config.hover == .expand)
        var repaint = expansionRequested != expanded
        if expanded && !expansionRequested,
           let screen = NSScreen.screens.first(where: { $0.frame.intersects(bounds) }) {
            hoverAnchor = bounds
            let slots = state.expandedSlots
            let desiredWidth = slots.reduce(0) { $0 + StatusStrip.expandedWidth($1, config: state.config) }
                + CGFloat(max(0, slots.count - 1)) * 4
            let rightArea = screen.auxiliaryTopRightArea
            // Leave room for adjacent menu extras / system overflow chevron beside the camera housing.
            let leadingLimit = (rightArea?.minX ?? screen.frame.minX) + 2 * NSStatusBar.system.thickness
            usesOverflow = bounds.maxX - desiredWidth <= leadingLimit
        } else if expanded && usesOverflow && bounds != hoverAnchor,
                  NSScreen.screens.contains(where: { $0.frame.intersects(bounds) }) {
            hoverAnchor = bounds
            repaint = true
        } else if expanded && !usesOverflow && (!item.isVisible || !window.occlusionState.contains(.visible) || (hoverAnchor.contains(here) && !bounds.contains(here))) {
            // If macOS hides or shifts our widened status item behind the notch / overflow chevron,
            // seamlessly render the unfolded icons right inside the menu bar at the exact same anchor.
            usesOverflow = true
            repaint = true
        } else if !expanded { usesOverflow = false }
        expansionRequested = expanded
        if state.config.hover == .overview && inside && hover && !didDismissInside && !popover.isShown {
            openPanel(nil, hoverOnly: true)
        }
        if hoverPopover && !inside && !overPanel && now - lastInside >= max(0.23, state.config.hoverDelay) {
            popover.performClose(nil)
        }
        if moment != nil && now >= momentUntil { moment = nil; repaint = true }
        if repaint || now - launchTime < 1 { render() }
    }

    private func sample() {
        guard !sampling else { return }
        sampling = true
        var required = Set(state.expandedSlots)
        if popover.isShown || settingsWindow?.isVisible == true {
            required.formUnion(state.config.rows.filter { !state.config.hidden.contains($0) })
            if let selected = state.selected { required.insert(selected) }
        }
        if state.config.moments { required.formUnion([.battery,.volume,.wifi,.network,.disk]) }
        let requested = required
        samplingQueue.async { [monitor] in
            let data = monitor.sample(metrics: requested)
            DispatchQueue.main.async {
                self.sampling = false
                if self.state.config.moments, let event = Moments.change(from: self.state.readings, to: data) {
                    self.moment = event
                    self.momentUntil = ProcessInfo.processInfo.systemUptime + 2.7
                    self.strip.pulseMoment()
                }
                self.state.readings = data
                self.render()
            }
        }
    }

    private func render() {
        let expanded = expansionRequested && !usesOverflow
        let floating = expansionRequested && usesOverflow && !popover.isShown
        let closingFloating = !floating && !overflow.frame.isNull && !popover.isShown
        if floating {
            overflow.show(anchor: hoverAnchor, state: state, appearance: item.button?.effectiveAppearance)
        } else {
            overflow.close()
        }
        strip.alphaValue = floating ? 0 : 1
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let reveal = reduce ? 1 : min(1,(ProcessInfo.processInfo.systemUptime - launchTime)/0.55)
        let width = strip.display(metrics: expanded ? state.expandedSlots : [], state: state,
                                  moment: state.config.moments && !floating ? moment : nil, reveal: reveal)
        if let label = strip.arrangedSubviews.first?.accessibilityLabel(), !expanded {
            item.button?.setAccessibilityLabel(label)
        } else { item.button?.setAccessibilityLabel(L("折栏 · 已展开")) }
        if width != targetWidth {
            // Negotiate menu-bar space once. Intermediate widths make macOS
            // repeatedly reflow unrelated menu extras around the notch.
            item.length = width
            targetWidth = width
        }
        if (expanded != lastExpanded || closingFloating) && !reduce && state.config.duration > 0 {
            strip.animateTransition(expanding: expanded, style: state.config.animation, duration: state.config.duration)
        }
        lastExpanded = expanded
    }

    @objc private func statusAction() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true { rightClick() }
        else { click(nil) }
    }

    private func rightClick() {
        if state.config.rightClickOverview { openPanel(nil, hoverOnly: false) }
        else { showSettings() }
    }

    private func click(_ initial: Metric?) {
        var metric = initial
        if let window = strip.window, !strip.visibleMetrics.isEmpty {
            let local = strip.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
            if let i = strip.arrangedSubviews.firstIndex(where: { $0.frame.contains(local) }), strip.visibleMetrics.indices.contains(i) {
                metric = strip.visibleMetrics[i]
            }
        }
        if pinned && popover.isShown && state.selected == metric { popover.performClose(nil); return }
        openPanel(metric, hoverOnly: false)
    }

    private func maximumPopoverHeight() -> CGFloat {
        let screen = item.button?.window?.screen ?? NSScreen.main
        let visible = screen?.visibleFrame.height ?? 800
        return min(680, max(200, visible - 72))
    }

    private func estimatedPanelHeight(for metric: Metric?) -> CGFloat {
        guard metric == nil else { return min(maximumPopoverHeight(), 360) }
        let rows = state.config.rows.filter { !state.config.hidden.contains($0) }
        let profileHeight: CGFloat = (state.config.showProfiles && !state.config.profiles.isEmpty) ? 94 : 8
        let rowHeight: CGFloat = state.config.details ? 45 : 38
        let total = profileHeight + CGFloat(max(1, rows.count)) * rowHeight + 48
        return min(maximumPopoverHeight(), max(140, total))
    }

    private func updatePopoverHeight(_ rawHeight: CGFloat) {
        let clamped = min(maximumPopoverHeight(), max(120, ceil(rawHeight)))
        let target = NSSize(width: 336, height: clamped)
        guard abs(popover.contentSize.height - target.height) >= 1 || abs(popover.contentSize.width - target.width) >= 1 else { return }
        popover.contentSize = target
    }

    private func openPanel(_ metric: Metric?, hoverOnly: Bool) {
        guard let button = item.button else { return }
        state.selected = metric
        hoverPopover = hoverOnly
        pinned = !hoverOnly
        if !popover.isShown {
            popover.contentSize = NSSize(width: 336, height: estimatedPanelHeight(for: metric))
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        render()
        sample()
    }

    func popoverDidClose(_ notification: Notification) {
        pinned = false
        hoverPopover = false
        didDismissInside = true
        render()
    }

    private func window<V: View>(_ title: String, content: V) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: content))
        w.title = title
        w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }

    private func showWelcome() {
        if guide == nil { guide = window(L("欢迎使用折栏"), content: FoldTour(state: state).frame(width: 520, height: 430)) }
        guide?.title = L("欢迎使用折栏")
        guide?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettings() {
        if popover.isShown { popover.performClose(nil) }
        if settingsWindow == nil {
            let w = window(L("折栏设置"), content: Preferences(state: state, updater: updater))
            w.setContentSize(NSSize(width: 720, height: 580))
            w.center()
            settingsWindow = w
        }
        settingsWindow?.title = L("折栏设置")
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        sample()
    }

    private func offerUpdate(_ version: String) {
        guard settingsWindow?.isVisible != true else { return }
        let alert = NSAlert()
        alert.messageText = Lf("发现新版本 %@", version)
        alert.informativeText = L("下载已校验。重新打开折栏后会换成这个版本。")
        alert.addButton(withTitle: L("重新打开"))
        alert.addButton(withTitle: L("稍后"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            updater.installAvailable()
        } else {
            updater.skip()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
}
