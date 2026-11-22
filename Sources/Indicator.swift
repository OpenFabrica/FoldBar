import AppKit

enum Indicator {
    /// Generates a closed rounded-square-to-circle perimeter sampled clockwise starting from
    /// the bottom-center (angle = -90° / 270° in standard CoreGraphics coordinates).
    /// `roundness = 1.0` produces a true circle; `roundness = 0.0` produces DuoBar's crisp squircle.
    private static func perimeterPoints(center: CGPoint, halfSize: CGFloat, roundness: CGFloat, samples: Int = 240) -> [(point: CGPoint, length: CGFloat)] {
        let clamped = min(1, max(0, roundness))
        let cornerRadius = max(2.8, min(halfSize, 3.0 + (halfSize - 3.0) * clamped))
        let inner = halfSize - cornerRadius

        // Build clockwise polyline around the rounded rect starting from bottom-center (0, -halfSize):
        // 1. bottom-center -> bottom-left corner start
        // 2. bottom-left arc (-90° -> -180°)
        // 3. left edge -> top-left corner start
        // 4. top-left arc (180° -> 90°)
        // 5. top edge -> top-right corner start
        // 6. top-right arc (90° -> 0°)
        // 7. right edge -> bottom-right corner start
        // 8. bottom-right arc (0° -> -90°)
        // 9. bottom-right corner end -> bottom-center
        var raw: [CGPoint] = []
        raw.reserveCapacity(samples + 16)

        func appendLine(_ a: CGPoint, _ b: CGPoint, steps: Int) {
            guard hypot(b.x - a.x, b.y - a.y) > 0.001 else { return }
            for i in 0..<steps {
                let t = CGFloat(i) / CGFloat(steps)
                raw.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        func appendArc(cx: CGFloat, cy: CGFloat, start: CGFloat, end: CGFloat, steps: Int) {
            for i in 0..<steps {
                let t = CGFloat(i) / CGFloat(steps)
                let a = start + (end - start) * t
                raw.append(CGPoint(x: cx + cos(a) * cornerRadius, y: cy + sin(a) * cornerRadius))
            }
        }

        let arcSteps = max(12, samples / 8)
        let edgeSteps = max(6, samples / 16)
        let cx = center.x, cy = center.y

        // Start at bottom-center going clockwise (to the left)
        appendLine(CGPoint(x: cx, y: cy - halfSize), CGPoint(x: cx - inner, y: cy - halfSize), steps: edgeSteps)
        appendArc(cx: cx - inner, cy: cy - inner, start: -.pi / 2, end: -.pi, steps: arcSteps)
        appendLine(CGPoint(x: cx - halfSize, y: cy - inner), CGPoint(x: cx - halfSize, y: cy + inner), steps: edgeSteps)
        appendArc(cx: cx - inner, cy: cy + inner, start: .pi, end: .pi / 2, steps: arcSteps)
        appendLine(CGPoint(x: cx - inner, y: cy + halfSize), CGPoint(x: cx + inner, y: cy + halfSize), steps: edgeSteps)
        appendArc(cx: cx + inner, cy: cy + inner, start: .pi / 2, end: 0, steps: arcSteps)
        appendLine(CGPoint(x: cx + halfSize, y: cy + inner), CGPoint(x: cx + halfSize, y: cy - inner), steps: edgeSteps)
        appendArc(cx: cx + inner, cy: cy - inner, start: 0, end: -.pi / 2, steps: arcSteps)
        appendLine(CGPoint(x: cx + inner, y: cy - halfSize), CGPoint(x: cx, y: cy - halfSize), steps: edgeSteps)
        raw.append(CGPoint(x: cx, y: cy - halfSize))

        var result: [(point: CGPoint, length: CGFloat)] = []
        result.reserveCapacity(raw.count)
        var acc: CGFloat = 0
        for i in raw.indices {
            if i > 0 { acc += hypot(raw[i].x - raw[i - 1].x, raw[i].y - raw[i - 1].y) }
            result.append((raw[i], acc))
        }
        return result
    }

    private static func point(atFraction t: CGFloat, on perimeter: [(point: CGPoint, length: CGFloat)]) -> CGPoint {
        guard let last = perimeter.last, last.length > 0 else { return .zero }
        var wrapped = t.truncatingRemainder(dividingBy: 1)
        if wrapped < 0 { wrapped += 1 }
        let target = wrapped * last.length
        var lo = 0, hi = perimeter.count - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if perimeter[mid].length <= target { lo = mid } else { hi = mid }
        }
        let a = perimeter[lo], b = perimeter[hi]
        let span = max(0.0001, b.length - a.length)
        let frac = (target - a.length) / span
        return CGPoint(x: a.point.x + (b.point.x - a.point.x) * frac,
                       y: a.point.y + (b.point.y - a.point.y) * frac)
    }

    private static func subPath(from t0: CGFloat, to t1: CGFloat, on perimeter: [(point: CGPoint, length: CGFloat)]) -> CGPath? {
        guard t1 - t0 > 0.001, let total = perimeter.last?.length, total > 0 else { return nil }
        let path = CGMutablePath()
        let steps = max(4, Int(ceil((t1 - t0) * 140)))
        for i in 0...steps {
            let f = t0 + (t1 - t0) * CGFloat(i) / CGFloat(steps)
            let p = point(atFraction: f, on: perimeter)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }

    static func image(config: Configuration, readings: [Metric: Reading], preview: Double? = nil, reveal: CGFloat = 1, foreground explicitForeground: NSColor? = nil) -> NSImage {
        let style = config.appearance
        let slots = config.assignment
        let ring = preview ?? readings[slots.ring]?.level
        let bar = preview ?? readings[slots.bar]?.level
        let side = 22 * style.scale
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            context.scaleBy(x: rect.width / 24, y: rect.height / 24)
            let foreground = explicitForeground ?? NSColor.labelColor
            let level = min(1, max(0, ring ?? 0))

            let ink: [NSColor]
            switch style.palette {
            case .auto:
                if level < 0.2 {
                    ink = [NSColor.systemRed, NSColor.systemPink]
                } else if level < 0.8 {
                    ink = [NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.14, alpha: 1),
                           NSColor(calibratedRed: 0.99, green: 0.86, blue: 0.26, alpha: 1)]
                } else {
                    ink = [NSColor(calibratedRed: 0.22, green: 0.84, blue: 0.36, alpha: 1),
                           NSColor(calibratedRed: 0.32, green: 0.90, blue: 0.48, alpha: 1)]
                }
            case .mono:
                ink = [foreground]
            default:
                ink = style.palette.colors
            }

            let center = CGPoint(x: 12, y: 12)
            let strokeWidth: CGFloat
            switch style.thickness {
            case ..<1.6: strokeWidth = 2.1
            case ..<2.5: strokeWidth = 2.95
            default: strokeWidth = 3.75
            }
            let halfSize: CGFloat = 10.0 - (strokeWidth - 2.95) * 0.35
            let perimeter = perimeterPoints(center: center, halfSize: halfSize, roundness: CGFloat(style.roundness))
            let totalLen = perimeter.last?.length ?? 64

            func strokeSpan(_ t0: CGFloat, _ t1: CGFloat, width: CGFloat, colors: [NSColor]) {
                guard let path = subPath(from: t0, to: t1, on: perimeter) else { return }
                context.saveGState()
                defer { context.restoreGState() }
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.setLineWidth(width)
                context.addPath(path)
                if colors.count > 1,
                   let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                             colors: colors.map(\.cgColor) as CFArray, locations: nil) {
                    context.replacePathWithStrokedPath()
                    context.clip()
                    context.drawLinearGradient(gradient,
                                               start: CGPoint(x: 2, y: 10),
                                               end: CGPoint(x: 22, y: 14),
                                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                } else {
                    context.setStrokeColor(colors[0].cgColor)
                    context.strokePath()
                }
            }

            // Perimeter t=0 is bottom-center; t=0.5 is top-center; clockwise increases t.
            // Ring spans from bottom-left (t = 0.145) over the top to bottom-right (t = 0.855).
            // Bottom bar occupies bottom arc centered at t=0 (from t = -0.105 to +0.105).
            let number = ring.map { String(Int((min(1, max(0, $0)) * 100).rounded())) } ?? "–"
            let ringStart: CGFloat = 0.145
            let ringEnd: CGFloat = 0.855
            let ringTotal = ringEnd - ringStart
            let topGap: CGFloat = !style.ringPercent ? 0 : (number.count < 3 ? 0.145 : 0.19)
            let activeSweep = ringTotal - topGap

            func ringPart(_ from: Double, _ to: Double, colors: [NSColor]) {
                guard to > from else { return }
                let f = CGFloat(from), t = CGFloat(to)
                if topGap == 0 {
                    strokeSpan(ringStart + activeSweep * f, ringStart + activeSweep * t, width: strokeWidth, colors: colors)
                } else {
                    if f < 0.5 {
                        strokeSpan(ringStart + activeSweep * f, ringStart + activeSweep * min(0.5, t), width: strokeWidth, colors: colors)
                    }
                    if t > 0.5 {
                        strokeSpan(ringStart + activeSweep * max(0.5, f) + topGap, ringStart + activeSweep * t + topGap, width: strokeWidth, colors: colors)
                    }
                }
            }

            let progress = max(0, min(1, reveal))
            let fill = level * progress
            let trackColor = (style.palette == .mono ? foreground : ink[0]).withAlphaComponent(0.24)
            let ringColors = style.ring == .gradient ? ink : [ink[0]]
            let segCount = style.ring == .segments ? 8 : 1
            for i in 0..<segCount {
                let gapFrac = segCount == 1 ? 0 : Double((strokeWidth * 0.7 + 0.85) / totalLen) / Double(activeSweep)
                let from = Double(i) / Double(segCount) + gapFrac / 2
                let to = Double(i + 1) / Double(segCount) - gapFrac / 2
                if style.track { ringPart(from, to, colors: [trackColor]) }
                let fillTo = min(to, fill)
                if fillTo > from {
                    let colorIndex = min(ink.count - 1, i * ink.count / segCount)
                    ringPart(from, fillTo, colors: style.ring == .segments ? [ink[colorIndex]] : ringColors)
                }
            }

            if style.ringPercent {
                drawText(number, at: CGPoint(x: 12, y: 12 + halfSize + 0.1), size: number.count < 3 ? 6.0 : 5.4, ink: foreground)
            }

            // Bottom bar (solid curved/flat arc OR 4 DuoBar-style circular dots along bottom perimeter)
            let barHalfSpan: CGFloat = 0.098
            let barWidth: CGFloat = max(2.0, strokeWidth * 0.84)
            let fillBar = min(1, max(0, bar ?? 0)) * progress

            if style.segmentedBar {
                // 4 circular dots ordered left-to-right along bottom perimeter (t from +barHalfSpan down to -barHalfSpan)
                let dotCount = 4
                let dotDiameter: CGFloat = max(2.35, strokeWidth * 0.9)
                for i in 0..<dotCount {
                    let u = CGFloat(i) / CGFloat(dotCount - 1)
                    let t = barHalfSpan * (1 - 2 * u) // left (+barHalfSpan) to right (-barHalfSpan)
                    let pos = point(atFraction: t, on: perimeter)
                    let part = min(1, max(0, fillBar * Double(dotCount) - Double(i)))

                    if style.track {
                        context.setFillColor(foreground.withAlphaComponent(0.26).cgColor)
                        context.fillEllipse(in: CGRect(x: pos.x - dotDiameter / 2, y: pos.y - dotDiameter / 2,
                                                       width: dotDiameter, height: dotDiameter))
                    }
                    if part > 0 {
                        var scale: CGFloat = 1
                        var alpha: CGFloat = 1
                        switch style.fill {
                        case .fade: alpha = CGFloat(part)
                        case .grow: scale = 0.45 + 0.55 * CGFloat(part)
                        case .snap: alpha = part >= 0.5 ? 1 : 0
                        }
                        if alpha > 0.01 {
                            let d = dotDiameter * scale
                            context.setFillColor(foreground.withAlphaComponent(alpha).cgColor)
                            context.fillEllipse(in: CGRect(x: pos.x - d / 2, y: pos.y - d / 2, width: d, height: d))
                        }
                    }
                }
            } else {
                // Solid bar from left (+barHalfSpan) to right (-barHalfSpan) — note clockwise decreases x at bottom,
                // so left-to-right means decreasing t from +barHalfSpan toward -barHalfSpan; we reverse start/end.
                let leftT = 1.0 - barHalfSpan  // wait: t=0 is bottom center, t>0 goes LEFT, t<0 (1-t) goes RIGHT!
                let rightT = 1.0 + barHalfSpan // so left-to-right is from t = +barHalfSpan (left) through 0 to -barHalfSpan (right)
                _ = (leftT, rightT)
                // Draw from right-to-left in positive-increasing t: t0 = -barHalfSpan (right), t1 = +barHalfSpan (left)
                // For fill left-to-right: starts at +barHalfSpan (left) and moves toward -barHalfSpan (right)
                if style.track {
                    strokeSpan(-barHalfSpan, barHalfSpan, width: barWidth, colors: [foreground.withAlphaComponent(0.24)])
                }
                if fillBar > 0.01 {
                    let span = barHalfSpan * 2 * CGFloat(fillBar)
                    strokeSpan(barHalfSpan - span, barHalfSpan, width: barWidth, colors: [foreground])
                }
            }

            context.setAlpha(progress)
            drawCenter(slots.center, reading: readings[slots.center], ink: foreground, context: context)

            // Draw subtle DuoBar-style charging bolt badge at upper-right of the ring when charging.
            if slots.ring == .battery && readings[.battery]?.events.charging == true && preview == nil && !style.ringPercent {
                drawChargingBadge(at: CGPoint(x: 19.6, y: 19.6), ink: foreground, context: context)
            }
            return true
        }
        image.isTemplate = style.palette == .mono
        return image
    }

    /// Renders a DuoBar Pro Live Moment directly inside the compact single-icon footprint
    /// so notifications never widen the menu bar or push adjacent icons behind the notch.
    static func momentImage(moment: Moment, config: Configuration, reveal: CGFloat = 1, foreground explicitForeground: NSColor? = nil) -> NSImage {
        let style = config.appearance
        let side = 22 * style.scale
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            context.scaleBy(x: rect.width / 24, y: rect.height / 24)

            let foreground = explicitForeground ?? NSColor.labelColor
            let strokeWidth: CGFloat
            switch style.thickness {
            case ..<1.6: strokeWidth = 2.1
            case ..<2.5: strokeWidth = 2.95
            default: strokeWidth = 3.75
            }
            let halfSize: CGFloat = 10.0 - (strokeWidth - 2.95) * 0.35
            let perimeter = perimeterPoints(center: CGPoint(x: 12, y: 12), halfSize: halfSize, roundness: CGFloat(style.roundness))
            let progress = max(0, min(1, reveal))

            let fillLevel: Double
            let colors: [NSColor]
            let centerSymbol: String?
            let centerNumber: String?
            var showCornerBolt = false

            switch moment.kind {
            case .pluggedIn(let level):
                fillLevel = max(0.25, level)
                colors = [NSColor.systemCyan, NSColor.systemBlue]
                centerSymbol = "bolt.fill"
                centerNumber = nil
                showCornerBolt = true
            case .unplugged(let level):
                fillLevel = max(0.15, level)
                colors = [NSColor.systemOrange, NSColor.systemYellow]
                centerSymbol = "battery.50"
                centerNumber = nil
            case .fullyCharged:
                fillLevel = 1.0
                colors = [NSColor.systemGreen, NSColor.systemMint]
                centerSymbol = "bolt.fill"
                centerNumber = nil
            case .lowBattery(let percent):
                fillLevel = max(0.08, Double(percent) / 100.0)
                colors = [NSColor.systemRed, NSColor.systemPink]
                centerSymbol = nil
                centerNumber = "\(percent)"
            case .lowPower(let enabled):
                fillLevel = enabled ? 1.0 : 0.4
                colors = enabled ? [NSColor.systemYellow, NSColor.systemOrange] : [NSColor.systemGreen, NSColor.systemTeal]
                centerSymbol = "leaf.fill"
                centerNumber = nil
            case .audioOutput(let isAirPods):
                fillLevel = 0.85
                colors = [NSColor.systemCyan, NSColor.systemBlue]
                centerSymbol = isAirPods ? "airpodspro" : "headphones"
                centerNumber = nil
            case .volume(let level, let muted):
                fillLevel = muted ? 0.12 : max(0.08, level)
                colors = muted ? [NSColor.systemOrange, NSColor.systemRed] : [NSColor.systemCyan, NSColor.systemBlue]
                if muted || level <= 0.001 { centerSymbol = "speaker.slash.fill" }
                else if level < 0.34 { centerSymbol = "speaker.wave.1.fill" }
                else if level < 0.67 { centerSymbol = "speaker.wave.2.fill" }
                else { centerSymbol = "speaker.wave.3.fill" }
                centerNumber = nil
            case .disk(let mounted):
                fillLevel = mounted ? 0.88 : 0.3
                colors = mounted ? [NSColor.systemIndigo, NSColor.systemBlue] : [NSColor.systemOrange, NSColor.systemYellow]
                centerSymbol = mounted ? "externaldrive.fill" : "eject.fill"
                centerNumber = nil
            case .network(let connected):
                fillLevel = connected ? 1.0 : 0.18
                colors = connected ? [NSColor.systemGreen, NSColor.systemTeal] : [NSColor.systemRed, NSColor.systemOrange]
                centerSymbol = connected ? "network" : "wifi.slash"
                centerNumber = nil
            case .wifi:
                fillLevel = 0.9
                colors = [NSColor.systemBlue, NSColor.systemCyan]
                centerSymbol = "wifi"
                centerNumber = nil
            }

            let ringStart: CGFloat = 0.145
            let ringEnd: CGFloat = 0.855
            let ringSweep = ringEnd - ringStart
            let activeColors = style.palette == .mono ? [foreground] : colors

            func drawArc(_ t0: CGFloat, _ t1: CGFloat, width: CGFloat, strokeColors: [NSColor]) {
                guard let path = subPath(from: t0, to: t1, on: perimeter) else { return }
                context.saveGState()
                defer { context.restoreGState() }
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.setLineWidth(width)
                context.addPath(path)
                if strokeColors.count > 1,
                   let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                             colors: strokeColors.map(\.cgColor) as CFArray, locations: nil) {
                    context.replacePathWithStrokedPath()
                    context.clip()
                    context.drawLinearGradient(gradient, start: CGPoint(x: 2, y: 10), end: CGPoint(x: 22, y: 14),
                                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                } else {
                    context.setStrokeColor(strokeColors[0].cgColor)
                    context.strokePath()
                }
            }

            if style.track {
                drawArc(ringStart, ringEnd, width: strokeWidth, strokeColors: [activeColors[0].withAlphaComponent(0.22)])
            }
            drawArc(ringStart, ringStart + ringSweep * CGFloat(fillLevel) * progress, width: strokeWidth, strokeColors: activeColors)

            // Crisp bottom bar accent matching DuoBar-05 Live Moments
            let barHalfSpan: CGFloat = 0.095
            drawArc(-barHalfSpan, barHalfSpan, width: max(1.65, strokeWidth * 0.85), strokeColors: [foreground.withAlphaComponent(0.95)])

            context.setAlpha(progress)
            if let number = centerNumber {
                drawText(number, at: CGPoint(x: 12, y: 12.1), size: 8.2, ink: foreground)
            } else if let symbolName = centerSymbol,
                      let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
                    .applying(.init(paletteColors: [foreground]))
                let styled = symbol.withSymbolConfiguration(cfg) ?? symbol
                let maxW: CGFloat = 11.8
                let maxH: CGFloat = 10.2
                let aspect = styled.size.width / max(1, styled.size.height)
                let w = aspect >= maxW / maxH ? maxW : maxH * aspect
                let h = w / max(0.1, aspect)
                styled.draw(in: CGRect(x: 12 - w / 2, y: 12.2 - h / 2, width: w, height: h))
            }

            if showCornerBolt {
                drawChargingBadge(at: CGPoint(x: 19.8, y: 19.8), ink: foreground, context: context)
            }
            return true
        }
        image.isTemplate = style.palette == .mono
        return image
    }

    private static func drawChargingBadge(at center: CGPoint, ink: NSColor, context: CGContext) {
        guard let bolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil) else { return }
        let cfg = NSImage.SymbolConfiguration(pointSize: 5.5, weight: .bold)
            .applying(.init(paletteColors: [ink]))
        let styled = bolt.withSymbolConfiguration(cfg) ?? bolt
        let w: CGFloat = 5.0
        let h: CGFloat = 6.2
        context.saveGState()
        styled.draw(in: CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h))
        context.restoreGState()
    }

    /// Renders a miniature style preview icon for Settings (Ring style or Bar style picker).
    static func stylePreview(ring: RingStyle, segmentedBar: Bool, palette: Palette = .mono) -> NSImage {
        var config = Configuration(base: Assignment(ring: .battery, center: .bluetooth, bar: .network))
        config.appearance.ring = ring
        config.appearance.segmentedBar = segmentedBar
        config.appearance.palette = palette
        config.appearance.thickness = 2.0
        config.appearance.track = true
        config.appearance.roundness = 1.0
        config.appearance.scale = 1.15
        let mock: [Metric: Reading] = [
            .battery: Reading(value: "75%", detail: "", level: 0.72),
            .bluetooth: Reading(value: "已连接", detail: "", level: 1, events: MetricEvents(connected: true)),
            .network: Reading(value: "12 KB/s", detail: "", level: 0.65)
        ]
        return image(config: config, readings: mock)
    }

    private static func drawText(_ value: String, at center: CGPoint, size: CGFloat, ink: NSColor) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .bold)
        let label = NSAttributedString(string: value, attributes: [.font: font, .foregroundColor: ink])
        let sz = label.size()
        label.draw(at: CGPoint(x: center.x - sz.width / 2, y: center.y - sz.height / 2))
    }

    private static func drawCenter(_ metric: Metric, reading: Reading?, ink: NSColor, context: CGContext) {
        let level = reading?.level.map { min(1, max(0, $0)) }
        switch metric {
        case .cpu, .memory, .disk:
            drawText(level.map { String(Int(($0 * 100).rounded())) } ?? "–",
                     at: CGPoint(x: 12, y: 12.1), size: 7.8, ink: ink)
        case .wifi where glyph(metric, reading: reading) == "wifi":
            let strength = level ?? (reading?.events.connected == true ? 1 : 0)
            let dot = CGPoint(x: 12, y: 8.9)
            ink.setFill()
            context.fillEllipse(in: CGRect(x: dot.x - 1.2, y: dot.y - 1.2, width: 2.4, height: 2.4))
            for (radius, threshold) in [(3.9, 0.2), (6.7, 0.55)] {
                context.setLineCap(.round)
                context.setLineWidth(1.75)
                context.setStrokeColor(ink.withAlphaComponent(strength >= threshold ? 1 : 0.24).cgColor)
                context.addArc(center: dot, radius: radius, startAngle: .pi / 3.7, endAngle: .pi - .pi / 3.7, clockwise: false)
                context.strokePath()
            }
        case .bluetooth:
            context.setStrokeColor(ink.withAlphaComponent(reading?.events.connected == true ? 1 : 0.65).cgColor)
            context.setLineWidth(1.4)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.move(to: CGPoint(x: 9.2, y: 14.8))
            for point in [CGPoint(x: 14.9, y: 9.5), CGPoint(x: 12, y: 6.7), CGPoint(x: 12, y: 17.5),
                          CGPoint(x: 14.9, y: 14.7), CGPoint(x: 9.2, y: 9.4)] { context.addLine(to: point) }
            context.strokePath()
        default:
            let name = glyph(metric, reading: reading)
            guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return }
            let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
                .applying(.init(paletteColors: [ink]))
            let styled = symbol.withSymbolConfiguration(cfg) ?? symbol
            let maxW: CGFloat = 12.2
            let maxH: CGFloat = 10.0
            let aspect = styled.size.width / max(1, styled.size.height)
            let w = aspect >= maxW / maxH ? maxW : maxH * aspect
            let h = w / max(0.1, aspect)
            styled.draw(in: CGRect(x: 12 - w / 2, y: 12.1 - h / 2, width: w, height: h))
        }
    }

    static func glyph(_ metric: Metric, reading: Reading?) -> String {
        let level = min(1, max(0, reading?.level ?? 0))
        switch metric {
        case .wifi: return reading?.events.connected == false || reading?.level == 0 && reading?.events.connected != true ? "wifi.slash" : "wifi"
        case .bluetooth: return reading?.events.connected == true ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash"
        case .battery:
            if reading?.events.charging == true { return "battery.100.bolt" }
            return "battery." + String(Int((level * 4).rounded()) * 25)
        case .volume:
            if reading?.events.muted == true || level == 0 { return "speaker.slash" }
            return level < 0.34 ? "speaker.wave.1" : (level < 0.67 ? "speaker.wave.2" : "speaker.wave.3")
        default: return metric.symbol
        }
    }
}
