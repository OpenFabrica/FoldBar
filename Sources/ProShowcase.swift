import AppKit
import SwiftUI

struct ProShowcase: View {
    @ObservedObject var state: BarState
    let openTour: () -> Void
    let jumpToIndicator: () -> Void

    @State private var hoverUnfold = false
    @State private var momentIndex = 0
    @State private var appliedPreset: Int?

    private var momentSamples: [Moment] { Moment.previewSamples }

    var body: some View {
        VStack(spacing: 0) {
            // Main Dark Bento Showcase Card matching DuoBar Pro
            VStack(spacing: 14) {
                heroHeader
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    unfoldCard
                    customizeCard
                    momentsCard
                    detailsCard
                }
            }
            .padding(18)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.08, blue: 0.095))
                    RadialGradient(
                        colors: [Color(red: 0.56, green: 0.24, blue: 0.44).opacity(0.42), .clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: 230
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
            )
            .padding(.horizontal, 20)
            .padding(.top, 20)

            // Secondary Action Link ("See Pro in Action")
            Button(action: openTour) {
                HStack(spacing: 6) {
                    Image(systemName: "play.circle")
                        .font(.system(size: 13.5, weight: .medium))
                    Text(L("观看交互导览"))
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(Color.accentColor)
                .padding(.vertical, 11)
            }
            .buttonStyle(.plain)

            Divider().opacity(0.55)

            // Footer Bar (Unlocked locally — zero paywall)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L("全部 Pro 能力已启用"))
                            .font(.system(size: 13, weight: .semibold))
                        Text(L("本地完整版"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.green.opacity(0.14)))
                    }
                    Text(L("自定义槽位、悬停展开、渐变与分段样式、实时提示及方案切换均已免费开放。"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 10)
                Button(L("去定制图标"), action: jumpToIndicator)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2.8)) } catch { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    momentIndex = (momentIndex + 1) % momentSamples.count
                }
            }
        }
    }

    // MARK: - Hero Banner

    private var heroHeader: some View {
        HStack(spacing: 14) {
            // App Mark Badge
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.08, green: 0.14, blue: 0.22), Color(red: 0.04, green: 0.07, blue: 0.12)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 50, height: 50)
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 0.8))
                Image(nsImage: showcaseBadge(palette: .grass, ring: .solid, center: .bluetooth, roundness: 0.28, level: 0.84))
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(width: 34, height: 34)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(L("折栏 Pro"))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("三项状态合而为一，重塑你的菜单栏。"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()

            VStack(spacing: 5) {
                Image(nsImage: showcaseBadge(palette: .aurora, ring: .gradient, center: .cpu, roundness: 0.3, level: 0.68, centerLevel: 0.42))
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(width: 44, height: 44)
                Text(L("CPU · Aurora 渐变"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 2)
    }

    // MARK: - 2×2 Interactive Bento Cards

    private var unfoldCard: some View {
        bentoCard(title: L("一个图标，悬停即展开")) {
            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) { hoverUnfold.toggle() }
            } label: {
                HStack(spacing: 10) {
                    if hoverUnfold {
                        Label("2.4 MB/s", systemImage: "arrow.up.arrow.down")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                        Image(systemName: "wifi")
                            .font(.system(size: 11, weight: .semibold))
                        Image(systemName: "battery.75")
                            .font(.system(size: 12, weight: .semibold))
                    } else {
                        Image(nsImage: showcaseBadge(palette: .grass, ring: .gradient, center: .wifi, roundness: 1.0, level: 0.8))
                            .resizable().interpolation(.high).scaledToFit()
                            .frame(width: 22, height: 22)
                        Text(L("悬停或点击展开"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Image(systemName: "switch.2")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.white.opacity(0.11)))
                .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.6))
            }
            .buttonStyle(.plain)
            .onHover { inside in
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) { hoverUnfold = inside }
            }
        }
    }

    private var customizeCard: some View {
        let presets: [(String, Palette, RingStyle, Metric, Double)] = [
            ("Grass", .grass, .solid, .bluetooth, 0.25),
            ("Rose", .rose, .gradient, .volume, 0.32),
            ("Aurora", .aurora, .segments, .cpu, 0.28)
        ]
        return bentoCard(title: L("打造专属指示器")) {
            HStack(spacing: 14) {
                ForEach(Array(presets.enumerated()), id: \.offset) { idx, item in
                    Button {
                        state.config.appearance.palette = item.1
                        state.config.appearance.ring = item.2
                        state.config.appearance.roundness = item.4
                        appliedPreset = idx
                    } label: {
                        Image(nsImage: showcaseBadge(palette: item.1, ring: item.2, center: item.3, roundness: item.4, level: 0.78, centerLevel: 0.42))
                            .resizable().interpolation(.high).scaledToFit()
                            .frame(width: 30, height: 30)
                            .padding(5)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(appliedPreset == idx ? Color.white.opacity(0.16) : Color.white.opacity(0.05))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(Lf("一键应用 %@ 风格", item.0))
                }
            }
        }
    }

    private var momentsCard: some View {
        let current = momentSamples[momentIndex]
        return bentoCard(title: L("实时状态提示")) {
            Button {
                state.previewMoment = current
            } label: {
                HStack(spacing: 10) {
                    Image(nsImage: momentPreview(current))
                        .resizable().interpolation(.high).scaledToFit()
                        .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(current.text)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(L("点击在菜单栏试看"))
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
                }
            }
            .buttonStyle(.plain)
            .help(L("在顶部菜单栏预览这条状态提示"))
        }
    }

    private var detailsCard: some View {
        bentoCard(title: L("详情与配置方案")) {
            HStack(spacing: 9) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 24, height: 24)
                    .overlay {
                        Image(systemName: "battery.100")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("电池"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(state.readings[.battery]?.detail ?? L("电池供电"))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 6)
                Text(state.readings[.battery]?.value ?? "76%")
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.08)))
            .frame(maxWidth: 185)
        }
    }

    private func bentoCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            content()
            Spacer(minLength: 8)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 132)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
        )
    }

    // MARK: - Dark-Appearance Preview Renderers

    private func showcaseBadge(palette: Palette, ring: RingStyle, center: Metric, roundness: Double, level: Double, centerLevel: Double = 0.8) -> NSImage {
        var cfg = Configuration(base: Assignment(ring: .battery, center: center, bar: .network))
        cfg.appearance.palette = palette
        cfg.appearance.ring = ring
        cfg.appearance.roundness = roundness
        cfg.appearance.thickness = 2.0
        cfg.appearance.segmentedBar = false
        cfg.appearance.track = true
        cfg.appearance.scale = 1.4
        let mock: [Metric: Reading] = [
            .battery: Reading(value: "78%", detail: "", level: level),
            .bluetooth: Reading(value: "已连接", detail: "", level: 1, events: MetricEvents(connected: true)),
            .wifi: Reading(value: "已连接", detail: "", level: 1, events: MetricEvents(connected: true)),
            .volume: Reading(value: "65%", detail: "", level: 0.65),
            .cpu: Reading(value: "42%", detail: "", level: centerLevel),
            .network: Reading(value: "2.4 MB/s", detail: "", level: 0.65)
        ]
        return Indicator.image(config: cfg, readings: mock, foreground: .white)
    }

    private func momentPreview(_ moment: Moment) -> NSImage {
        var cfg = state.config
        cfg.appearance.roundness = 0.28
        cfg.appearance.scale = 1.4
        return Indicator.momentImage(moment: moment, config: cfg, foreground: .white)
    }
}
