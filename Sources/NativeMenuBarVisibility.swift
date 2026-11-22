import AppKit
import ApplicationServices

/// Holds the native menu-bar restriction while folded. Call from the main thread.
final class NativeMenuBarVisibility {
    enum Failure: Error {
        case notInstalled, unavailable, notAuthorized, boundaryUnavailable, activationFailed
    }

    enum Restriction {
        case folded, alwaysHidden
    }

    private struct RunningApp {
        let pid: pid_t
        let bundleIdentifier: String
    }

    private enum Section: Int {
        case visible, hidden, alwaysHidden
    }

    private struct MenuBar {
        let bounds: CGRect
        let dividerX: CGFloat
        let alwaysHiddenX: CGFloat?
    }

    private struct Layout {
        let runningBundles: Set<String>
        let sections: [String: Section]

        func hiding(_ restriction: Restriction) -> Set<String> {
            Set(sections.compactMap { bundle, section in
                let hidden = section == .alwaysHidden || (restriction == .folded && section == .hidden)
                return hidden ? bundle : nil
            })
        }
    }

    private static let systemItemHosts: Set = [
        "com.apple.MenuBarAgent", "com.apple.controlcenter", "com.apple.systemuiserver",
        "com.apple.SystemUIServer", "com.apple.TextInputMenuAgent"
    ]

    private var generation = 0
    private var hold: FBMenuBarVisibilityHold?
    private var layout: Layout?

    static var isInstalled: Bool { isInApplications(Bundle.main.bundleURL) }

    static var isAvailable: Bool {
        if #available(macOS 27, *) { return FBMenuBarVisibilityAvailable() }
        return false
    }

    static var isAuthorized: Bool { AXIsProcessTrusted() }

    static func requestAuthorization() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private static func isInApplications(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix("/Applications/")
    }

    /// Changes the held restriction on the main queue. Reads geometry from an expanded bar
    /// only, because Accessibility can report stale frames for icons hidden by an assertion.
    func apply(_ restriction: Restriction, at boundary: CGRect, alwaysHidden: CGRect?, on screen: NSScreen,
               completion: @escaping (Result<Bool, Error>) -> Void) {
        guard Self.isInstalled, let ownBundle = Bundle.main.bundleIdentifier else {
            return completion(.failure(Failure.notInstalled))
        }
        guard Self.isAvailable else { return completion(.failure(Failure.unavailable)) }
        guard Self.isAuthorized else { return completion(.failure(Failure.notAuthorized)) }

        generation += 1
        let request = generation
        if hold != nil, let layout {
            return restrict(layout, mode: restriction, generation: request, completion: completion)
        }

        let screenFrame = screen.frame
        let screens = NSScreen.screens
        guard !boundary.isEmpty, screenFrame.contains(CGPoint(x: boundary.midX, y: boundary.midY)),
              let primary = screens.first else {
            return completion(.failure(Failure.boundaryUnavailable))
        }
        let menuY = screenFrame.maxY - boundary.maxY
        let dividerOffset = screenFrame.maxX - boundary.midX
        let alwaysHiddenOffset = alwaysHidden.map { screenFrame.maxX - $0.midX }
        let bars = screens.map { display in
            let frame = display.frame
            return MenuBar(bounds: CGRect(x: frame.minX, y: primary.frame.maxY - frame.maxY + menuY,
                                          width: frame.width, height: boundary.height),
                           dividerX: frame.maxX - dividerOffset,
                           alwaysHiddenX: alwaysHiddenOffset.map { frame.maxX - $0 })
        }
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> RunningApp? in
            guard let bundle = app.bundleIdentifier,
                  app.bundleURL.map({ !["xpc", "appex"].contains($0.pathExtension) }) ?? true else { return nil }
            return RunningApp(pid: app.processIdentifier, bundleIdentifier: bundle)
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let layout = Self.snapshot(apps, ownBundle: ownBundle, bars: bars)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == request else { return }
                self.restrict(layout, mode: restriction, generation: request, completion: completion)
            }
        }
    }

    func expand() {
        generation += 1
        hold?.invalidate()
        hold = nil
        layout = nil
    }

    private func restrict(_ layout: Layout, mode: Restriction, generation request: Int,
                          completion: @escaping (Result<Bool, Error>) -> Void) {
        let hidden = layout.hiding(mode)
        guard !hidden.isEmpty else {
            expand()
            return completion(.success(false))
        }

        // Use the OS allow-list. Unreadable and newly launched bundles are allowed
        // when possible because their location cannot establish a hide request.
        let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        let allowed = layout.runningBundles.union(running).subtracting(hidden)
        FBMenuBarRestrictVisibility(allowed.sorted()) { [weak self] hold, error in
            guard let self, self.generation == request else {
                hold?.invalidate()
                return
            }
            guard let hold else {
                if let error { NSLog("FoldBar: menu-bar visibility failed (%@)", String(describing: error)) }
                self.expand()
                return completion(.failure(Failure.activationFailed))
            }
            let previous = self.hold
            self.hold = hold
            self.layout = layout
            previous?.invalidate()
            completion(.success(true))
        }
    }

    private static func snapshot(_ apps: [RunningApp], ownBundle: String, bars: [MenuBar]) -> Layout {
        var sections: [String: Section] = [:]
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: apps.count) { index in
            let app = apps[index]
            guard app.bundleIdentifier != ownBundle, !systemItemHosts.contains(app.bundleIdentifier) else { return }
            // A bundle with any visible or unreadable item takes its most visible section.
            let section = statusItems(pid: app.pid)?.map { Self.section(of: $0, bars: bars) }.min {
                $0.rawValue < $1.rawValue
            } ?? .visible
            lock.withLock {
                let current = sections[app.bundleIdentifier] ?? section
                sections[app.bundleIdentifier] = current.rawValue < section.rawValue ? current : section
            }
        }
        return Layout(runningBundles: Set(apps.map(\.bundleIdentifier)).union([ownBundle]), sections: sections)
    }

    private static func statusItems(pid: pid_t) -> [AXUIElement]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        var extras: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &extras)
        if result == .attributeUnsupported || result == .noValue { return [] }
        guard result == .success, let extras, CFGetTypeID(extras) == AXUIElementGetTypeID() else { return nil }
        return axChildren(of: extras as! AXUIElement)
    }

    private static func axChildren(of element: AXUIElement) -> [AXUIElement]? {
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success else { return nil }
        return children as? [AXUIElement]
    }

    private static func section(of item: AXUIElement, bars: [MenuBar]) -> Section {
        guard let frame = frame(of: item), frame.width > 0, frame.height > 0,
              let bar = bars.first(where: {
                  $0.bounds.contains(CGPoint(x: frame.midX, y: frame.midY)) &&
                  frame.minX >= $0.bounds.minX - 1 && frame.maxX <= $0.bounds.maxX + 1
              }) else { return .visible }
        if frame.midX >= bar.dividerX { return .visible }
        if let boundary = bar.alwaysHiddenX, frame.midX < boundary { return .alwaysHidden }
        return .hidden
    }

    private static func frame(of item: AXUIElement) -> CGRect? {
        var point: CFTypeRef?
        var size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, kAXPositionAttribute as CFString, &point) == .success,
              AXUIElementCopyAttributeValue(item, kAXSizeAttribute as CFString, &size) == .success,
              let point, let size,
              CFGetTypeID(point) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(point as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        return CGRect(origin: origin, size: dimensions)
    }
}
