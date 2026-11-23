import SwiftUI
import AppKit

struct MetricDetails: View {
    let metric: Metric
    let reading: Reading?
    @State private var hoverAction = false

    private let memoryColors: [Color] = [.blue, .purple, .orange, .mint]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let reading {
                // Hero Readout Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(reading.value)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Spacer()
                        Text(reading.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }

                    if metric == .network || metric == .cpu {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Text(L("最近一分钟"))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if metric == .network {
                                    HStack(spacing: 4) {
                                        Circle().fill(Color.blue).frame(width: 6, height: 6)
                                        Text(L("下载"))
                                    }
                                    HStack(spacing: 4) {
                                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                                        Text(L("上传"))
                                    }
                                }
                            }
                            .font(.system(size: 11, weight: .medium))
                            MetricGraph(history: reading.history, network: metric == .network)
                        }
                    }

                    if metric == .memory {
                        memoryBar(reading)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))

                if metric == .battery {
                    BatteryEnergyPanel(lowPower: reading.events.lowPower)
                }

                // Facts Card
                if !reading.facts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(reading.facts.enumerated()), id: \.offset) { index, fact in
                            if index > 0 {
                                Divider().opacity(0.55).padding(.leading, 12)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    if metric == .memory && index < memoryColors.count {
                                        Circle()
                                            .fill(memoryColors[index])
                                            .frame(width: 7, height: 7)
                                    }
                                    Text(fact.label)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                    Spacer(minLength: 4)
                                    Text(fact.text)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .monospacedDigit()
                                        .multilineTextAlignment(.trailing)
                                        .textSelection(.enabled)
                                }
                                if metric == .disk, let fraction = fact.fraction {
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.primary.opacity(0.1))
                                            Capsule()
                                                .fill(fraction > 0.88 ? Color.orange : Color.accentColor)
                                                .frame(width: max(4, geo.size.width * min(1, max(0, fraction))))
                                        }
                                    }
                                    .frame(height: 5)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取…")).font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            }

            if let action = destination {
                Button {
                    NSWorkspace.shared.open(action.1)
                } label: {
                    HStack {
                        Text(action.0)
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(hoverAction ? 0.09 : 0.05))
                    )
                }
                .buttonStyle(.plain)
                .onHover { hoverAction = $0 }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func memoryBar(_ reading: Reading) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 1.5) {
                ForEach(Array(reading.facts.prefix(4).enumerated()), id: \.offset) { i, fact in
                    let w = max(0, geometry.size.width * (fact.fraction ?? 0))
                    if w > 0.5 {
                        Rectangle()
                            .fill(memoryColors[i])
                            .frame(width: w)
                            .help("\(fact.label) · \(fact.text)")
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 8)
        .background(Color.primary.opacity(0.1), in: Capsule())
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private var destination: (String, URL)? {
        let entry: (String, String)
        switch metric {
        case .cpu, .memory:
            guard let monitor = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return nil }
            return (L("打开活动监视器…"), monitor)
        case .battery: entry = (L("打开系统电池设置…"), "com.apple.Battery-Settings.extension")
        case .disk: entry = (L("打开系统存储设置…"), "com.apple.settings.Storage")
        case .network: entry = (L("打开系统网络设置…"), "com.apple.Network-Settings.extension")
        default: return nil
        }
        guard let url = URL(string: "x-apple.systempreferences:" + entry.1) else { return nil }
        return (entry.0, url)
    }
}

private struct MetricGraph: View {
    let history: [GraphSample]
    let network: Bool

    var body: some View {
        Canvas { context, size in
            guard let end = history.last?.timestamp else { return }
            let maxY = network ? max(1, history.map { max($0.first, $0.second) }.max() ?? 1) : 1
            for dashed in [0.25, 0.5, 0.75] {
                var guide = Path()
                guide.move(to: CGPoint(x: 0, y: size.height * dashed))
                guide.addLine(to: CGPoint(x: size.width, y: size.height * dashed))
                context.stroke(guide, with: .color(.secondary.opacity(0.18)), style: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
            }
            func trace(_ key: KeyPath<GraphSample, Double>, color: Color) {
                guard !history.isEmpty else { return }
                var line = Path()
                var area = Path()
                var firstX: CGFloat = 0
                var lastX: CGFloat = 0
                for (index, sample) in history.enumerated() {
                    let x = max(0, 1 - (end - sample.timestamp) / 60) * size.width
                    let y = (1 - min(1, max(0, sample[keyPath: key] / maxY))) * (size.height - 5) + 2.5
                    let point = CGPoint(x: x, y: y)
                    if index == 0 {
                        firstX = x
                        line.move(to: point)
                        area.move(to: CGPoint(x: x, y: size.height))
                        area.addLine(to: point)
                    } else {
                        line.addLine(to: point)
                        area.addLine(to: point)
                    }
                    lastX = x
                }
                area.addLine(to: CGPoint(x: lastX, y: size.height))
                area.addLine(to: CGPoint(x: firstX, y: size.height))
                area.closeSubpath()

                let gradient = Gradient(colors: [color.opacity(0.26), color.opacity(0.02)])
                context.fill(area, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            }
            trace(\.first, color: .blue)
            if network { trace(\.second, color: .orange) }
        }
        .frame(height: 62)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityLabel(network ? L("最近一分钟的上下行速率曲线") : L("最近一分钟的 CPU 使用率曲线"))
    }
}
