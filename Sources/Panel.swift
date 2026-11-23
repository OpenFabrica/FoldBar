import AppKit
import SwiftUI

private struct ContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct Panel: View {
    @ObservedObject var state: BarState
    let settings: () -> Void
    let quit: () -> Void
    var onHeightChange: (CGFloat) -> Void = { _ in }
    @State private var hovered: Metric?
    @State private var hoveredProfile: UUID?
    @State private var hoverSettings = false
    @State private var hoverQuit = false
    @State private var hoverBack = false
    @State private var hoverSystemLink = false

    private var shown: [Metric] { state.config.rows.filter { !state.config.hidden.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let metric = state.selected {
                detailHeader(metric)
                Divider().opacity(0.65)
            }

            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    if let metric = state.selected {
                        VStack(alignment: .leading, spacing: 10) {
                            detail(metric)
                            if let pane = systemPane(for: metric),
                               let url = URL(string: "x-apple.systempreferences:" + pane) {
                                detailSystemLink(title: Lf("打开系统%@设置…", metric.title), url: url)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    } else {
                        overview
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: ContentHeight.self, value: geometry.size.height)
                })
            }
            .id(state.selected)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onPreferenceChange(ContentHeight.self) { contentHeight in
                guard contentHeight > 0 else { return }
                let chromeHeight: CGFloat = state.selected != nil ? 45 : 41
                onHeightChange(contentHeight + chromeHeight)
            }

            if state.selected == nil {
                Divider().opacity(0.65).padding(.horizontal, 12)
                footer
            }
        }
        .frame(width: 336)
        .frame(maxHeight: .infinity, alignment: .top)
        .id(state.config.language)
        .onChange(of: state.selected) { _, _ in
            hovered = nil
            hoverBack = false
            hoverSystemLink = false
        }
    }

    // MARK: - Detail Header

    private func detailHeader(_ metric: Metric) -> some View {
        HStack(spacing: 8) {
            Button {
                state.selected = nil
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 24, height: 24)
                    .background(hoverBack ? Color.primary.opacity(0.1) : Color.primary.opacity(0.05), in: Circle())
            }
            .buttonStyle(.plain)
            .onHover { hoverBack = $0 }
            .accessibilityLabel(L("返回总览"))
            .help(L("返回总览"))

            Text(metric.title)
                .font(.system(size: 14, weight: .semibold))
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: 0) {
            if state.config.showProfiles && !state.config.profiles.isEmpty {
                profileStrip
                Divider().opacity(0.65).padding(.horizontal, 12).padding(.bottom, 6)
            }

            VStack(spacing: 2) {
                if shown.isEmpty {
                    VStack(spacing: 8) {
                        Text(L("尚未选择要显示的指标"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button(L("在设置中配置…"), action: settings)
                            .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    ForEach(shown, id: \.self) { metric in
                        if metric == .volume {
                            volumeRow
                        } else {
                            metricRow(metric)
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, state.config.showProfiles && !state.config.profiles.isEmpty ? 0 : 8)
            .padding(.bottom, 6)
        }
    }

    private var profileStrip: some View {
        let profiles = state.config.profiles
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: min(3, max(1, profiles.count)))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(L("配置方案"))
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.4)
            }
            .foregroundStyle(.secondary)
            .padding(.leading, 2)

            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(profiles) { profile in
                    let active = state.config.assignment == profile.assignment
                    let isHovered = hoveredProfile == profile.id
                    Button {
                        state.config.assignment = profile.assignment
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: profile.symbol)
                                .font(.system(size: 14, weight: .medium))
                            Text(profile.displayName)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(active ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(active ? Color.accentColor : Color.primary.opacity(isHovered ? 0.13 : 0.08))
                        )
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside { hoveredProfile = profile.id }
                        else if hoveredProfile == profile.id { hoveredProfile = nil }
                    }
                    .accessibilityLabel(Lf("切换方案 %@", profile.displayName))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 10)
    }

    private func metricRow(_ metric: Metric) -> some View {
        let reading = state.readings[metric]
        let badge = badgeStyle(for: metric, reading: reading)
        let showValue = shouldShowRightValue(for: metric, reading: reading)

        return Button {
            state.selected = metric
        } label: {
            HStack(spacing: 11) {
                Circle()
                    .fill(badge.background)
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemName: badge.symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(badge.foreground)
                    }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(metric.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if state.config.details {
                        let subtitle = rowSubtitle(for: metric, reading: reading)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 6)

                if showValue, let text = reading?.value {
                    Text(text)
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.primary.opacity(0.88))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hovered == metric ? Color.primary.opacity(0.08) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = metric }
            else if hovered == metric { hovered = nil }
        }
        .accessibilityLabel(metric.title)
        .accessibilityValue([reading?.value, state.config.details ? reading?.detail : nil]
            .compactMap { $0 }.joined(separator: "，"))
    }

    /// DuoBar-style unified Volume row: circular mute badge on left, title + value + chevron
    /// on top right, and the sleek blue-track Control Center slider directly beneath.
    private var volumeRow: some View {
        let reading = state.readings[.volume]
        return ControlCenterVolumeRow(
            reading: reading,
            isHovered: hovered == .volume,
            openDetail: { state.selected = .volume }
        )
        .onHover { inside in
            if inside { hovered = .volume }
            else if hovered == .volume { hovered = nil }
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Button(action: settings) {
                Text(L("折栏设置…"))
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(hoverSettings ? Color.primary.opacity(0.08) : .clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { hoverSettings = $0 }
            .accessibilityLabel(L("折栏设置"))

            Spacer()

            Button(action: quit) {
                Text(L("退出"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(hoverQuit ? .primary : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(hoverQuit ? Color.primary.opacity(0.08) : .clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { hoverQuit = $0 }
            .accessibilityLabel(L("退出应用"))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }

    // MARK: - Badge & Subtitle Helpers

    private func badgeStyle(for metric: Metric, reading: Reading?) -> (symbol: String, background: Color, foreground: Color) {
        let neutralBg = Color.primary.opacity(0.11)
        switch metric {
        case .battery:
            let level = reading?.level ?? 1
            let charging = reading?.events.charging == true
            let full = reading?.events.fullyCharged == true
            let color: Color = (charging || full || level >= 0.8) ? Color(nsColor: .systemGreen)
                : (level <= 0.2 ? Color(nsColor: .systemRed) : Color(nsColor: .systemOrange))
            let sym = charging ? "battery.100.bolt" : (level <= 0.2 ? "battery.25" : "battery.100")
            return (sym, color, .white)
        case .wifi:
            let active = reading?.events.connected == true
            return (active ? "wifi" : "wifi.slash", active ? Color.accentColor : neutralBg, active ? .white : .primary)
        case .bluetooth:
            let active = reading?.events.connected == true || (reading?.value != L("关闭") && reading?.value != "—")
            return ("dot.radiowaves.left.and.right", active ? Color.accentColor : neutralBg, active ? .white : .primary)
        default:
            return (metric.symbol, neutralBg, .primary)
        }
    }

    private func shouldShowRightValue(for metric: Metric, reading: Reading?) -> Bool {
        if metric == .wifi && reading?.events.connected == true && state.config.details {
            return false // SSID / Connected is cleanly displayed on the subtitle line like DuoBar
        }
        return true
    }

    private func rowSubtitle(for metric: Metric, reading: Reading?) -> String {
        guard let reading else { return "" }
        if metric == .wifi {
            if let ssid = reading.events.networkName, !ssid.isEmpty { return ssid }
            return reading.value
        }
        return reading.detail
    }

    // MARK: - Detail Routing

    @ViewBuilder private func detail(_ metric: Metric) -> some View {
        switch metric {
        case .wifi: WiFiPanel(allowSwitching: $state.config.allowSwitching)
        case .bluetooth: BluetoothPanel(allowSwitching: state.config.allowSwitching)
        case .volume: SoundPanel()
        case .display: DisplayPanel()
        case .battery, .network, .memory, .cpu, .disk:
            MetricDetails(metric: metric, reading: state.readings[metric])
        }
    }

    private func systemPane(for metric: Metric) -> String? {
        [.wifi: "com.apple.wifi-settings-extension",
         .bluetooth: "com.apple.BluetoothSettings",
         .volume: "com.apple.Sound-Settings.extension",
         .display: "com.apple.Displays-Settings.extension"][metric]
    }

    private func detailSystemLink(title: String, url: URL) -> some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(hoverSystemLink ? 0.09 : 0.05))
            )
        }
        .buttonStyle(.plain)
        .onHover { hoverSystemLink = $0 }
    }
}
