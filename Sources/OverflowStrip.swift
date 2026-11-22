import AppKit

/// Renders the unfolded icons directly inside the menu bar (`statusWindow + 1`)
/// whenever widening the `NSStatusItem` natively would cause macOS to hide it
/// behind the camera housing or menu bar overflow chevron.
final class OverflowStrip {
    private let panel: NSPanel
    private let background = NSVisualEffectView()
    let strip = StatusStrip()

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.title = L("折栏展开项目")
        panel.setAccessibilityLabel(L("折栏展开项目"))
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        panel.collectionBehavior = [.transient, .canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false

        background.material = .menu
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerCurve = .continuous
        background.layer?.borderWidth = 0.5
        background.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        background.layer?.masksToBounds = true

        background.addSubview(strip)
        strip.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            strip.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            strip.centerYAnchor.constraint(equalTo: background.centerYAnchor)
        ])
        panel.contentView = background
    }

    var frame: CGRect { panel.isVisible ? panel.frame : .null }
    func close() { if panel.isVisible { panel.orderOut(nil) } }

    func show(anchor: CGRect, state: BarState, appearance: NSAppearance? = nil) {
        if let appearance {
            panel.appearance = appearance
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            background.material = isDark ? .hudWindow : .menu
            background.layer?.borderColor = (isDark ? NSColor.white : NSColor.black).withAlphaComponent(0.22).cgColor
            strip.foregroundOverride = isDark ? .white : .labelColor
        }
        let width = strip.display(metrics: state.expandedSlots, state: state, moment: nil, reveal: 1) + 18
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) else { close(); return }
        let notchRight = screen.auxiliaryTopRightArea?.minX ?? screen.frame.minX
        let minX = max(screen.frame.minX + 4, notchRight + 4)
        let maxX = screen.frame.maxX - width - 4
        let x = max(minX, min(anchor.maxX - width, maxX))
        let height: CGFloat = min(28, max(26, anchor.height))
        let y = round(anchor.midY - height / 2)
        let frame = CGRect(x: x, y: y, width: width, height: height)
        background.layer?.cornerRadius = height / 2
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible {
            panel.orderFrontRegardless()
            if state.config.duration > 0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                strip.animateTransition(expanding: true, style: state.config.animation, duration: state.config.duration)
            }
        }
    }
}
