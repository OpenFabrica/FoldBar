import AppKit

final class StatusStrip: NSStackView {
    var choose: ((Metric?) -> Void)?
    var secondaryClick: (() -> Void)?
    var foregroundOverride: NSColor?
    private(set) var visibleMetrics: [Metric] = []
    private var controls: [NSButton] = []
    private var widths: [NSLayoutConstraint] = []
    private var heights: [NSLayoutConstraint] = []
    private var presentation: [Metric?] = []
    private var lastBadge: NSImage?
    private var badgeKey: BadgeKey?

    private struct BadgeKey: Equatable {
        var appearance: Appearance
        var slots: Assignment
        var levels: [Int]
        var symbol: String
        var reveal: Int
        var theme: String
    }

    private class Segment: NSButton {
        var rightClick: (() -> Void)?
        override func rightMouseDown(with event: NSEvent) { rightClick?() }
        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { rightClick?() }
            else { super.mouseDown(with: event) }
        }
    }

    static func expandedWidth(_ metric: Metric, config: Configuration) -> CGFloat {
        switch metric {
        case .wifi, .bluetooth: return 28
        case .battery:
            switch config.appearance.batteryPercent {
            case .hidden: return 30
            case .inside: return 34
            case .outside: return 56
            }
        case .network: return 76
        default: return 50
        }
    }

    func display(metrics: [Metric], state: BarState, moment: Moment?, reveal: CGFloat) -> CGFloat {
        let items: [Metric?] = metrics.isEmpty ? [nil] : metrics.map(Optional.some)
        visibleMetrics = metrics
        if items != presentation {
            controls.forEach { removeArrangedSubview($0); $0.removeFromSuperview() }
            controls.removeAll()
            widths.removeAll()
            heights.removeAll()
            presentation = items
            spacing = items.count > 1 ? 4 : 0
            for index in items.indices {
                let button = Segment()
                button.rightClick = { [weak self] in self?.secondaryClick?() }
                button.target = self
                button.action = #selector(press(_:))
                button.tag = index
                button.isBordered = false
                button.imageHugsTitle = true
                button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
                let width = button.widthAnchor.constraint(equalToConstant: 28)
                width.isActive = true
                let height = button.heightAnchor.constraint(equalToConstant: NSStatusBar.system.thickness)
                height.isActive = true
                addArrangedSubview(button)
                controls.append(button)
                widths.append(width)
                heights.append(height)
            }
        }
        var total: CGFloat = 0
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        for (index, metric) in items.enumerated() {
            let button = controls[index]
            let label: String
            var symbol: NSImage?
            var title = ""
            let width: CGFloat
            if let metric {
                let reading = state.readings[metric]
                label = metric.title + " " + (reading?.value ?? "—")
                let base = NSImage(systemSymbolName: Indicator.glyph(metric, reading: reading), accessibilityDescription: nil)
                symbol = base?.withSymbolConfiguration(symbolConfig) ?? base
                symbol?.isTemplate = true
                switch metric {
                case .bluetooth, .wifi: break
                case .battery:
                    switch state.config.appearance.batteryPercent {
                    case .hidden:
                        if let reading { symbol = batteryCapsule(reading, showText: false) }
                    case .outside:
                        if let reading { symbol = batteryCapsule(reading, showText: false) }
                        title = " " + (reading?.value ?? "—")
                    case .inside:
                        if let reading { symbol = batteryCapsule(reading, showText: true) }
                    }
                default:
                    title = " " + (reading?.value ?? "—")
                }
                width = Self.expandedWidth(metric, config: state.config)
            } else if let moment {
                symbol = Indicator.momentImage(moment: moment, config: state.config, reveal: reveal)
                title = ""
                label = "\(L("折栏")) · \(moment.text)"
                width = max(28, ceil(22 * state.config.appearance.scale) + 6)
            } else {
                let config = state.config
                let slots = config.assignment
                let key = BadgeKey(appearance: config.appearance, slots: slots,
                                   levels: Slot.allCases.map { Int((state.readings[slots[$0]]?.level ?? -1)*100) },
                                   symbol: Indicator.glyph(slots.center, reading: state.readings[slots.center]),
                                   reveal: Int(reveal*100), theme: effectiveAppearance.name.rawValue)
                if badgeKey != key {
                    badgeKey = key
                    lastBadge = Indicator.image(config: config, readings: state.readings, reveal: reveal)
                }
                symbol = lastBadge
                label = "\(L("折栏")) · " + Slot.allCases.map { slot in
                    let metric = slots[slot]
                    return metric.title + " " + (state.readings[metric]?.value ?? "—")
                }.joined(separator: ", ")
                width = max(28, ceil(22 * config.appearance.scale) + 6)
            }
            button.image = symbol
            if let fg = foregroundOverride {
                button.contentTintColor = fg
                button.attributedTitle = NSAttributedString(
                    string: title,
                    attributes: [
                        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                        .foregroundColor: fg
                    ]
                )
            } else {
                button.contentTintColor = nil
                button.title = title
            }
            button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = nil
            button.setAccessibilityLabel(label)
            widths[index].constant = width
            let targetHeight: CGFloat = metric == nil
                ? max(NSStatusBar.system.thickness, min(30, ceil(22 * state.config.appearance.scale) + 2))
                : NSStatusBar.system.thickness
            heights[index].constant = targetHeight
            total += width
        }
        return total + spacing * CGFloat(max(0, items.count - 1))
    }

    private func batteryCapsule(_ reading: Reading, showText: Bool) -> NSImage {
        let level = min(1, max(0, reading.level ?? 0))
        let label = reading.level.map { String(Int(($0 * 100).rounded())) } ?? "–"
        let charging = reading.events.charging == true
        let width: CGFloat = showText ? 29 : 25
        let bodyWidth: CGFloat = showText ? 24 : 20.5
        let icon = NSImage(size: NSSize(width: width, height: 15), flipped: false) { _ in
            let bodyRect = NSRect(x: 1, y: 1.5, width: bodyWidth, height: 12)
            let outline = NSBezierPath(roundedRect: bodyRect, xRadius: 3.3, yRadius: 3.3)
            NSColor.black.withAlphaComponent(0.34).setFill()
            outline.fill()

            let fillWidth = max(3.5, bodyRect.width * CGFloat(level))
            let fillClip = NSBezierPath(roundedRect: NSRect(x: bodyRect.minX, y: bodyRect.minY, width: fillWidth, height: bodyRect.height),
                                        xRadius: 3.0, yRadius: 3.0)
            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            NSColor.black.setFill()
            fillClip.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSColor.black.withAlphaComponent(0.72).setFill()
            NSBezierPath(roundedRect: NSRect(x: bodyRect.maxX + 1.0, y: 5.2, width: 1.8, height: 4.6), xRadius: 0.9, yRadius: 0.9).fill()

            if showText {
                let textString = charging ? "⚡" + label : label
                let text = NSAttributedString(
                    string: textString,
                    attributes: [
                        .font: NSFont.monospacedDigitSystemFont(ofSize: charging ? 8.0 : 8.8, weight: .bold),
                        .foregroundColor: NSColor.white
                    ]
                )
                let sz = text.size()
                NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut)
                text.draw(at: NSPoint(x: bodyRect.midX - sz.width / 2, y: bodyRect.midY - sz.height / 2 + 0.3))
            } else if charging, let bolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .bold)
                let styled = bolt.withSymbolConfiguration(cfg) ?? bolt
                NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut)
                styled.draw(in: NSRect(x: bodyRect.midX - 3.5, y: bodyRect.midY - 4.5, width: 7, height: 9))
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }

    func pulseMoment() {
        wantsLayer = true
        guard let button = controls.first else { return }
        button.wantsLayer = true
        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = [0.84, 1.08, 1.0]
        scale.keyTimes = [0, 0.55, 1]
        scale.duration = 0.28
        scale.timingFunction = CAMediaTimingFunction(name: .easeOut)
        button.layer?.add(scale, forKey: "fold.moment.pulse")
    }

    func animateTransition(expanding: Bool, style: AnimationStyle, duration: TimeInterval) {
        wantsLayer = true
        layoutSubtreeIfNeeded()
        for button in controls {
            button.wantsLayer = true
            let opacity = CABasicAnimation(keyPath: "opacity")
            opacity.fromValue = 0
            opacity.toValue = 1
            opacity.duration = duration
            button.layer?.add(opacity, forKey: "fold.opacity")
            guard style == .morph else { continue }
            let morph = CABasicAnimation(keyPath: "transform")
            let start = CATransform3DMakeTranslation(expanding ? bounds.maxX - button.frame.midX : 0, 0, 0)
            morph.fromValue = CATransform3DScale(start, expanding ? 0.35 : 1.4, expanding ? 0.6 : 1, 1)
            morph.toValue = CATransform3DIdentity
            morph.duration = duration
            morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            button.layer?.add(morph, forKey: "fold.transform")
        }
    }

    @objc private func press(_ sender: NSButton) { choose?(presentation[sender.tag]) }
}
