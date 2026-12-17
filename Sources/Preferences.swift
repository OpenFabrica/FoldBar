import AppKit
import ServiceManagement
import SwiftUI

private enum SettingsPage: String, CaseIterable {
    case indicator = "指示器", panel = "弹层", general = "通用", pro = "折栏 Pro"

    var title: String { L(rawValue) }

    var icon: String {
        switch self {
        case .indicator: "sparkles"
        case .panel: "list.bullet.rectangle"
        case .general: "gearshape.fill"
        case .pro: "crown.fill"
        }
    }

    var badgeColors: [Color] {
        switch self {
        case .indicator: [Color(red: 0.14, green: 0.56, blue: 1.0), Color(red: 0.0, green: 0.44, blue: 0.96)]
        case .panel: [Color(red: 0.14, green: 0.56, blue: 1.0), Color(red: 0.0, green: 0.44, blue: 0.96)]
        case .general: [Color(red: 0.62, green: 0.62, blue: 0.65), Color(red: 0.48, green: 0.48, blue: 0.52)]
        case .pro: [Color(red: 0.12, green: 0.78, blue: 0.42), Color(red: 0.05, green: 0.56, blue: 0.28)]
        }
    }
}

struct Preferences: View {
    @ObservedObject var state: BarState
    @ObservedObject var updater: AppUpdate
    @AppStorage("settingsPage") private var page = SettingsPage.indicator
    @State private var profileName = ""
    @State private var profileSymbol = "star.fill"
    @State private var addingProfile = false
    @State private var showingTour = false
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?
    @State private var hoveredRow: Metric?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailPane
        }
        .ignoresSafeArea(.all, edges: .top)
        .frame(width: 720, height: 580)
        .id(state.config.language)
        .preferredColorScheme(state.config.theme == .auto ? nil : state.config.theme == .dark ? .dark : .light)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SettingsPage.allCases, id: \.self) { item in
                let active = page == item
                Button {
                    showingTour = false
                    page = item
                } label: {
                    HStack(spacing: 10) {
                        SettingsBadge(symbol: item.icon, colors: item.badgeColors, size: 24, cornerRadius: 6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Color.white.opacity(active ? 0.32 : 0), lineWidth: 0.75)
                            )
                        Text(item.title)
                            .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? .white : .primary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(active ? Color.accentColor : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }

            Spacer()

            // Bottom 3-way Theme Selector (System / Light / Dark)
            HStack(spacing: 0) {
                ForEach(Theme.allCases, id: \.self) { theme in
                    let selected = state.config.theme == theme
                    Button {
                        state.config.theme = theme
                    } label: {
                        Text(theme.title)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? .white : .primary.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selected ? Color.accentColor : .clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )
            .help(L("设置窗口外观"))
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 12)
        .padding(.top, 52)
        .frame(width: 192)
        .frame(maxHeight: .infinity)
        .background(SidebarMaterial())
    }

    // MARK: - Detail Pane

    private var detailPane: some View {
        VStack(spacing: 0) {
            if page == .indicator {
                stickyPreviewHeader
                Divider().opacity(0.6)
            }

            if page == .pro {
                if showingTour {
                    FoldTour(state: state) { showingTour = false }
                        .padding(.top, 6)
                } else {
                    ProShowcase(
                        state: state,
                        openTour: { showingTour = true },
                        jumpToIndicator: { page = .indicator }
                    )
                }
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 20) {
                        switch page {
                        case .indicator: indicatorTab
                        case .panel: popoverTab
                        case .general: generalTab
                        case .pro: EmptyView()
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, page == .indicator ? 18 : 26)
                    .padding(.bottom, 26)
                }
                .id(page)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Indicator Tab

    private var stickyPreviewHeader: some View {
        ZStack {
            HStack {
                Text(L("预览"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                Spacer()
            }

            HStack(spacing: 24) {
                previewSample(L("实时"), nil)
                previewSample(L("低"), 0.15)
                previewSample(L("高"), 0.92)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 14)
    }

    private func previewSample(_ title: String, _ fraction: Double?) -> some View {
        VStack(spacing: 5) {
            Image(nsImage: Indicator.image(config: state.config, readings: state.readings, preview: fraction))
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 26 * state.config.appearance.scale, height: 26 * state.config.appearance.scale)
                .frame(width: 40, height: 40)
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var indicatorTab: some View {
        // Ring Section
        SettingsSection(title: L("外环")) {
            SettingsRow(badge: ("circle.dashed", [.green, Color(red: 0.14, green: 0.72, blue: 0.32)]), title: L("槽位")) {
                slotMenu(for: .ring)
            }
            cardDivider
            SettingsRow(badge: ("paintbrush.fill", [.green, Color(red: 0.14, green: 0.72, blue: 0.32)]), title: L("样式")) {
                HStack(spacing: 14) {
                    ForEach(RingStyle.allCases, id: \.self) { style in
                        StyleThumbnailButton(
                            title: style.title,
                            image: Indicator.stylePreview(ring: style, segmentedBar: false),
                            selected: state.config.appearance.ring == style
                        ) {
                            state.config.appearance.ring = style
                        }
                    }
                }
            }
            cardDivider
            switchRow(L("显示百分比"), badge: ("percent", [.green, Color(red: 0.14, green: 0.72, blue: 0.32)]),
                      isOn: $state.config.appearance.ringPercent)
        }

        // Center Section
        SettingsSection(title: L("中心")) {
            SettingsRow(badge: ("dot.radiowaves.left.and.right", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]), title: L("槽位")) {
                slotMenu(for: .center)
            }
        }

        // Bar Section
        SettingsSection(title: L("底条")) {
            SettingsRow(badge: ("minus", [.purple, Color(red: 0.72, green: 0.2, blue: 0.88)]), title: L("槽位")) {
                slotMenu(for: .bar)
            }
            cardDivider
            SettingsRow(badge: ("paintbrush.fill", [.purple, Color(red: 0.72, green: 0.2, blue: 0.88)]), title: L("样式")) {
                HStack(spacing: 18) {
                    StyleThumbnailButton(
                        title: L("实线"),
                        image: Indicator.stylePreview(ring: .solid, segmentedBar: false),
                        selected: !state.config.appearance.segmentedBar
                    ) {
                        state.config.appearance.segmentedBar = false
                    }
                    StyleThumbnailButton(
                        title: L("分段"),
                        image: Indicator.stylePreview(ring: .solid, segmentedBar: true),
                        selected: state.config.appearance.segmentedBar
                    ) {
                        state.config.appearance.segmentedBar = true
                    }
                }
            }
            if state.config.appearance.segmentedBar {
                cardDivider
                SettingsRow(badge: ("circle.grid.2x2.fill", [.purple, Color(red: 0.72, green: 0.2, blue: 0.88)]), title: L("分段填充")) {
                    InlineMenuPicker(
                        selection: $state.config.appearance.fill,
                        options: FillStyle.allCases,
                        label: { $0.title }
                    )
                }
            }
        }

        // Icon Section
        SettingsSection(title: L("图标")) {
            SettingsRow(badge: ("line.3.horizontal", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]), title: L("粗细")) {
                let choices: [(Double, String)] = [(1.25, L("细")), (2.0, L("标准")), (3.0, L("粗"))]
                let activeIndex = choices.firstIndex(where: { abs(state.config.appearance.thickness - $0.0) < 0.2 }) ?? 1
                HStack(spacing: 0) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { idx, item in
                        let selected = idx == activeIndex
                        Button {
                            state.config.appearance.thickness = item.0
                        } label: {
                            Text(item.1)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? .white : .primary)
                                .frame(width: 58, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(selected ? Color.accentColor : .clear)
                                )
                        }
                        .buttonStyle(.plain)
                        if idx < choices.count - 1 {
                            Rectangle()
                                .fill(Color.primary.opacity(idx == activeIndex || idx + 1 == activeIndex ? 0 : 0.16))
                                .frame(width: 1, height: 12)
                        }
                    }
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.08)))
            }
            cardDivider
            SettingsRow(badge: ("arrow.up.left.and.arrow.down.right", [.orange, Color(red: 0.96, green: 0.46, blue: 0.08)]), title: L("大小")) {
                Slider(value: $state.config.appearance.scale, in: 0.7...1.3, step: 0.1)
                    .controlSize(.small)
                    .frame(width: 170)
                    .accessibilityLabel(L("图标大小"))
            }
            cardDivider
            SettingsRow(badge: ("square.on.circle", [.indigo, Color(red: 0.34, green: 0.32, blue: 0.88)]), title: L("圆角")) {
                Slider(value: $state.config.appearance.roundness, in: 0...1, step: 1.0 / 6.0)
                    .controlSize(.small)
                    .frame(width: 170)
                    .accessibilityLabel(L("圆角"))
            }
            cardDivider
            switchRow(L("显示背景轨道"), badge: ("circle.dotted", [.gray, Color(red: 0.48, green: 0.48, blue: 0.52)]),
                      isOn: $state.config.appearance.track)
        }

        // Colors Section (DuoBar 9-swatch circular grid)
        SettingsSection(title: L("颜色")) {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Palette.allCases, id: \.self) { palette in
                    PaletteSwatchButton(palette: palette, selected: state.config.appearance.palette == palette) {
                        state.config.appearance.palette = palette
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
    }

    private func slotMenu(for slot: Slot) -> some View {
        let current = state.config.assignment[slot]
        let allowed = Metric.allCases.filter(slot.accepts)
        let binding = Binding(
            get: { state.config.assignment[slot] },
            set: { state.config.assignment[slot] = $0 }
        )
        return DuoMenuTrigger(title: current.title, symbol: current.symbol) {
            Picker(slot.title, selection: binding) {
                ForEach(allowed, id: \.self) { metric in
                    Label(metric.title, systemImage: metric.symbol).tag(metric)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    // MARK: - Popover Tab

    @ViewBuilder private var popoverTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSection(title: L("总览项目")) {
                ForEach(Array(state.config.rows.enumerated()), id: \.element) { index, metric in
                    if index > 0 { cardDivider }
                    HStack(spacing: 11) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.tertiary)
                        Image(systemName: metric.symbol)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.85))
                            .frame(width: 20)
                        Text(metric.title)
                            .font(.system(size: 13))
                        Spacer()
                        if hoveredRow == metric {
                            HStack(spacing: 2) {
                                moveButton(metric, up: true)
                                moveButton(metric, up: false)
                            }
                            .padding(.trailing, 4)
                        }
                        Toggle("", isOn: Binding(
                            get: { !state.config.hidden.contains(metric) },
                            set: { visible in
                                if visible { state.config.hidden.remove(metric) }
                                else { state.config.hidden.insert(metric) }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .accessibilityLabel(Lf("显示%@", metric.title))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { hoveredRow = metric }
                        else if hoveredRow == metric { hoveredRow = nil }
                    }
                    .draggable(metric.rawValue)
                    .dropDestination(for: String.self) { items, _ in
                        guard let first = items.first, let moved = Metric(rawValue: first), moved != metric else { return false }
                        state.moveRow(moved, before: metric)
                        return true
                    }
                }
            }

            HStack {
                Text(L("拖动左侧手柄可调整顺序"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                Spacer()
                Button(L("恢复默认顺序")) { state.config.rows = Configuration.rowOrder }
                    .buttonStyle(SubtlePillButtonStyle())
                    .disabled(state.config.rows == Configuration.rowOrder)
            }
        }

        SettingsSection(title: L("更多详情")) {
            SettingsRow(
                badge: ("text.alignleft", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]),
                title: L("显示详情"),
                subtitle: L("在总览每行下方显示第二行补充信息")
            ) {
                Toggle("", isOn: $state.config.details).labelsHidden().toggleStyle(.switch)
            }
            cardDivider
            SettingsRow(
                badge: ("wifi", [.cyan, Color(red: 0.05, green: 0.64, blue: 0.92)]),
                title: L("切换 Wi-Fi 与蓝牙设备"),
                tag: L("实验性"),
                subtitle: L("直接在弹层中切换网络和连接/断开已配对设备")
            ) {
                Toggle("", isOn: $state.config.allowSwitching).labelsHidden().toggleStyle(.switch)
            }
        }

        SettingsSection(title: L("配置方案")) {
            SettingsRow(badge: ("square.stack.3d.up.fill", [.indigo, Color(red: 0.36, green: 0.34, blue: 0.92)]), title: L("显示配置方案")) {
                Toggle("", isOn: $state.config.showProfiles).labelsHidden().toggleStyle(.switch)
            }

            ForEach(state.config.profiles) { profile in
                cardDivider
                let isCurrent = profile.assignment == state.config.assignment
                HStack(spacing: 10) {
                    Menu {
                        ForEach(Profile.availableSymbols, id: \.self) { sym in
                            Button {
                                state.updateProfile(profile.id, name: profile.name, symbol: sym)
                            } label: {
                                Label(sym == profile.symbol ? L("当前图标") : L("使用图标"), systemImage: sym)
                            }
                        }
                    } label: {
                        Image(systemName: profile.symbol)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(L("更换方案图标"))

                    Text(profile.displayName)
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 8)
                    Text(Slot.allCases.map { profile.assignment[$0].title }.joined(separator: " · "))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Button(isCurrent ? L("已应用") : L("应用")) {
                        state.config.assignment = profile.assignment
                    }
                    .buttonStyle(SubtlePillButtonStyle(active: isCurrent))
                    .disabled(isCurrent)

                    Button {
                        state.config.profiles.removeAll { $0.id == profile.id }
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Lf("删除%@", profile.displayName))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            }

            cardDivider
            VStack(alignment: .leading, spacing: 10) {
                if addingProfile {
                    HStack(spacing: 8) {
                        TextField(L("输入方案名称…"), text: $profileName)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(saveProfile)
                        Button(L("保存"), action: saveProfile)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button(L("取消")) {
                            profileName = ""
                            addingProfile = false
                        }
                        .controlSize(.small)
                    }
                    HStack(spacing: 6) {
                        Text(L("图标")).font(.caption).foregroundStyle(.secondary)
                        ForEach(Profile.availableSymbols, id: \.self) { sym in
                            Button {
                                profileSymbol = sym
                            } label: {
                                Image(systemName: sym)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(profileSymbol == sym ? .white : .primary)
                                    .frame(width: 24, height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(profileSymbol == sym ? Color.accentColor : Color.primary.opacity(0.07))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Button {
                            addingProfile = true
                        } label: {
                            Label(L("保存当前组合"), systemImage: "plus")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .buttonStyle(SubtlePillButtonStyle())

                        Spacer()

                        let missingStarters = Profile.starters(.standard).filter { starter in
                            !state.config.profiles.contains { $0.name == starter.name && $0.assignment == starter.assignment }
                        }
                        if !missingStarters.isEmpty {
                            Button(L("补回默认方案")) {
                                state.config.profiles.append(contentsOf: missingStarters)
                            }
                            .buttonStyle(SubtlePillButtonStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func moveButton(_ metric: Metric, up: Bool) -> some View {
        let rows = state.config.rows
        let target = (rows.firstIndex(of: metric) ?? 0) + (up ? -1 : 1)
        return Button {
            if rows.indices.contains(target) { state.moveRow(metric, before: rows[target]) }
        } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 18, height: 18)
                .background(Color.primary.opacity(0.06), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!rows.indices.contains(target))
        .opacity(rows.indices.contains(target) ? 1 : 0.35)
        .accessibilityLabel(up ? Lf("上移%@", metric.title) : Lf("下移%@", metric.title))
    }

    private func saveProfile() {
        state.saveProfile(profileName, symbol: profileSymbol)
        profileName = ""
        profileSymbol = "star.fill"
        addingProfile = false
    }

    // MARK: - General Tab

    @ViewBuilder private var generalTab: some View {
        SettingsSection(title: L("启动")) {
            switchRow(L("登录时启动折栏"), badge: ("power", [.red, Color(red: 0.9, green: 0.18, blue: 0.2)]),
                      isOn: Binding(get: { loginStatus == .enabled || loginStatus == .requiresApproval }, set: setLogin))
            cardDivider
            menuRow(L("语言"), badge: ("globe", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]),
                    selection: $state.config.language, options: AppLanguage.allCases, format: { $0.menuTitle })
            if loginStatus == .requiresApproval {
                cardDivider
                HStack {
                    Text(L("需要在系统登录项设置中允许折栏"))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("打开登录项设置"), action: SMAppService.openSystemSettingsLoginItems)
                        .buttonStyle(SubtlePillButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            if let loginError {
                cardDivider
                Text(loginError)
                    .font(.caption).foregroundStyle(.orange)
                    .padding(.horizontal, 14).padding(.vertical, 8)
            }
        }

        SettingsSection(title: L("更新"), footer: updateFooter) {
            SettingsRow(badge: ("arrow.down.circle", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]),
                        title: Lf("版本 %@", updater.version)) {
                Button(updateButtonTitle) { updater.installAvailable() }
                    .buttonStyle(SubtlePillButtonStyle())
                    .disabled(updateBusy)
            }
        }

        SettingsSection(title: L("悬停"), footer: hoverFooterText) {
            menuRow(L("悬停在折栏图标上时"), badge: ("cursorarrow.rays", [.indigo, Color(red: 0.34, green: 0.34, blue: 0.95)]),
                    selection: $state.config.hover, options: HoverMode.allCases, format: { $0.title })
            cardDivider
            timeRow(L("延迟"), badge: ("timer", [.orange, Color(red: 0.96, green: 0.48, blue: 0.08)]),
                    value: $state.config.hoverDelay, presets: [0, 0.1, 0.15, 0.25, 0.5, 1], zero: L("立即"))
        }

        SettingsSection(title: L("展开图标")) {
            menuRow(L("动画"), badge: ("wand.and.stars", [.pink, Color(red: 0.94, green: 0.18, blue: 0.48)]),
                    selection: $state.config[dynamicMember: \.animation], options: AnimationStyle.allCases, format: { $0.title })
            cardDivider
            timeRow(L("动画时长"), badge: ("stopwatch.fill", [.red, Color(red: 0.94, green: 0.22, blue: 0.34)]),
                    value: $state.config.duration, presets: [0, 0.2, 0.35, 0.5, 0.75, 1], zero: L("关闭"))
            cardDivider
            timeRow(L("自动收合"), badge: ("arrow.down.right.and.arrow.up.left", [.teal, Color(red: 0.04, green: 0.68, blue: 0.78)]),
                    value: $state.config.closeDelay, presets: [1, 2, 3, 5, 8, 10])
            cardDivider
            menuRow(L("电量百分比"), badge: ("battery.100", [.green, Color(red: 0.14, green: 0.72, blue: 0.32)]),
                    selection: $state.config.appearance.batteryPercent, options: Percentage.allCases, format: { $0.title })
            cardDivider
            switchRow(L("水平翻转"), badge: ("arrow.left.and.right.righttriangle.left.righttriangle.right.fill", [.gray, Color(red: 0.5, green: 0.5, blue: 0.54)]),
                      isOn: $state.config.flip)
            cardDivider
            switchRow(L("始终展开图标"), badge: ("rectangle.expand.vertical", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]),
                      isOn: $state.config.alwaysExpanded)
            cardDivider
            switchRow(L("右键打开总览弹层"), badge: ("cursorarrow.click.2", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]),
                      isOn: $state.config.rightClickOverview)
        }

        SettingsSection(title: L("菜单栏"),
                        footer: state.config.foldMenuBar ? MenuBarFold.settingsHint : nil) {
            switchRow(L("折叠其他菜单栏图标"), badge: ("chevron.left.2", [.gray, Color(red: 0.48, green: 0.48, blue: 0.54)]),
                      isOn: $state.config.foldMenuBar)
            if state.config.foldMenuBar {
                cardDivider
                switchRow(L("菜单栏自动收起"), badge: ("timer", [.orange, .pink]),
                          isOn: $state.config.menuBarFold.autoCollapse)
                if state.config.menuBarFold.autoCollapse {
                    cardDivider
                    timeRow(L("收起延时"), badge: ("clock", [.orange, .pink]),
                            value: $state.config.menuBarFold.delay, presets: [5, 10, 15, 30, 60])
                }
                cardDivider
                switchRow(L("始终隐藏区"), badge: ("eye.slash", [.indigo, .blue]),
                          subtitle: L("按住 ⌥ 点击折叠按钮，可隐藏或显示分隔线及最左侧的始终隐藏区。"),
                          isOn: $state.config.menuBarFold.alwaysHidden)
                cardDivider
                switchRow(L("悬停菜单栏时展开"), badge: ("cursorarrow.rays", [.indigo, .blue]),
                          isOn: $state.config.menuBarFold.expandOnHover)
                cardDivider
                switchRow(L("展开时使用完整菜单栏"), badge: ("arrow.left.and.right", [.teal, .blue]),
                          isOn: $state.config.menuBarFold.fullMenuBar)
                cardDivider
                switchRow(L("启动时打开设置"), badge: ("gearshape", [.gray, .blue]),
                          isOn: $state.config.menuBarFold.showSettingsOnLaunch)
                cardDivider
                SettingsRow(badge: ("keyboard", [.gray, .blue]), title: L("折叠快捷键"),
                            subtitle: state.foldShortcutUnavailable ? L("该快捷键无法注册，请换一个组合。") : nil) {
                    FoldShortcutRecorder(shortcut: $state.config.menuBarFold.shortcut)
                }
            }
        }

        SettingsSection(title: L("状态提示")) {
            switchRow(L("显示状态提示"), badge: ("sparkles", [.orange, Color(red: 0.96, green: 0.52, blue: 0.1)]),
                      subtitle: L("接入电源、切换音频设备、调节音量或网络变化时在原图标内短暂动态提示"), isOn: $state.config.moments)
            if state.config.moments {
                cardDivider
                HStack(spacing: 8) {
                    Text(L("在菜单栏预览"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ForEach(Array(zip([L("充电"), L("耳机"), L("音量"), L("低电量")], Moment.previewSamples)), id: \.0) { label, sample in
                        Button(label) {
                            state.previewMoment = sample
                        }
                        .buttonStyle(SubtlePillButtonStyle())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            }
        }

        SettingsSection(title: L("帮助"), footer: L("按住 ⌘ 拖动菜单栏图标，可将折栏移到控制中心旁边。")) {
            SettingsRow(
                badge: ("play.rectangle.fill", [.blue, Color(red: 0.0, green: 0.44, blue: 0.96)]),
                title: L("快速浏览折栏的全部功能与交互")
            ) {
                Button(L("查看导览")) {
                    showingTour = true
                    page = .pro
                }
                .buttonStyle(SubtlePillButtonStyle())
            }
        }
    }

    private func menuRow<T: Hashable>(_ title: String, badge: (String, [Color]), selection: Binding<T>,
                                      options: [T], format: @escaping (T) -> String) -> some View {
        SettingsRow(badge: badge, title: title) {
            InlineMenuPicker(selection: selection, options: options, label: format)
        }
    }

    private func timeRow(_ title: String, badge: (String, [Color]), value: Binding<Double>,
                         presets: [Double], zero: String? = nil) -> some View {
        let options = presets.contains(value.wrappedValue) ? presets : (presets + [value.wrappedValue]).sorted()
        return menuRow(title, badge: badge, selection: value, options: options) { seconds in
            if seconds == 0, let zero { return zero }
            return Lf("%@ 秒", seconds.formatted(.number.precision(.fractionLength(0...2))))
        }
    }

    private func switchRow(_ title: String, badge: (String, [Color]), subtitle: String? = nil,
                           isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            SettingsRow(badge: badge, title: title, subtitle: subtitle) {
                Toggle(title, isOn: isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(title, isOn: isOn) }
    }

    private var updateBusy: Bool {
        switch updater.phase {
        case .checking, .downloading: true
        default: false
        }
    }

    private var updateButtonTitle: String {
        switch updater.phase {
        case .checking: L("正在检查更新…")
        case .downloading: L("正在下载更新…")
        case .ready: L("重新打开")
        case .available: L("下载并重新打开")
        case .failed: L("重试")
        case .idle, .current: L("检查更新")
        }
    }

    private var updateFooter: String {
        switch updater.phase {
        case .current: L("已是最新版本")
        case .available(let version), .ready(let version): Lf("发现新版本 %@", version)
        case .failed(let message): message
        case .idle, .checking, .downloading: L("发布版会自动检查 GitHub 上的新版本，并在校验签名后替换。")
        }
    }

    private var hoverFooterText: String {
        switch state.config.hover {
        case .expand: return L("悬停在图标上时展开三个独立入口，点击任意一项即可查看详情。")
        case .overview: return L("悬停在图标上时自动打开系统总览弹层，移开指针后关闭。")
        case .none: return L("仅在点击菜单栏图标时打开系统总览。")
        }
    }

    private var cardDivider: some View {
        Divider().opacity(0.55).padding(.leading, 50)
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        loginStatus = SMAppService.mainApp.status
    }
}

// MARK: - DuoBar-Style Reusable Settings Components

private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct SettingsBadge: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 26
    var cornerRadius: CGFloat = 6.5

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                content()
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.038))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.065), lineWidth: 0.5)
                    .allowsHitTesting(false)
            )

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
        }
    }
}

private struct SettingsRow<Control: View>: View {
    let badge: (String, [Color])
    let title: String
    var tag: String? = nil
    var subtitle: String? = nil
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            SettingsBadge(symbol: badge.0, colors: badge.1)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                    if let tag {
                        Text(tag)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 10)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct DuoMenuTrigger<MenuContent: View>: View {
    let title: String
    var symbol: String? = nil
    @ViewBuilder let menuContent: () -> MenuContent

    var body: some View {
        Menu(content: menuContent) {
            MenuValueLabel(title: title, symbol: symbol)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(title)
    }
}

private struct MenuValueLabel: View {
    let title: String
    var symbol: String? = nil
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .medium))
            }
            Text(title)
                .font(.system(size: 13))
                .monospacedDigit()
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(hovered ? .primary : .secondary)
                .frame(width: 20, height: 20)
                .background(Color.primary.opacity(hovered ? 0.13 : 0.08), in: Circle())
        }
        .foregroundStyle(.primary)
        .padding(.leading, 8)
        .padding(.trailing, 3)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(hovered ? 0.06 : 0))
        )
        .padding(.trailing, -3)
        .fixedSize()
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }
}

private struct InlineMenuPicker<T: Hashable>: View {
    @Binding var selection: T
    let options: [T]
    let label: (T) -> String

    var body: some View {
        DuoMenuTrigger(title: label(selection)) {
            Picker("", selection: $selection) {
                ForEach(options, id: \.self) { item in
                    Text(label(item)).tag(item)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }
}

private struct StyleThumbnailButton: View {
    let title: String
    let image: NSImage
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .opacity(selected ? 1 : 0.45)
                Text(title)
                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
                Capsule()
                    .fill(selected ? Color.accentColor : .clear)
                    .frame(width: 34, height: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct PaletteSwatchButton: View {
    let palette: Palette
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                swatchCircle
                    .frame(width: 28, height: 28)
                    .padding(3)
                    .overlay {
                        if selected {
                            Circle().stroke(Color.accentColor, lineWidth: 2)
                        }
                    }
                Text(palette.title)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var swatchCircle: some View {
        switch palette {
        case .auto:
            Circle()
                .fill(AngularGradient(
                    colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                    center: .center
                ))
        case .mono:
            ZStack {
                Circle().fill(Color.white)
                Circle()
                    .fill(Color.black)
                    .clipShape(DiagonalHalf())
                Circle().stroke(Color.primary.opacity(0.22), lineWidth: 0.75)
            }
        case .aurora:
            Circle()
                .fill(AngularGradient(
                    colors: [.cyan, .mint, .blue, .purple, .pink, .cyan],
                    center: .center
                ))
        default:
            Circle()
                .fill(LinearGradient(
                    colors: palette.colors.map(Color.init(nsColor:)),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        }
    }
}

private struct DiagonalHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct SubtlePillButtonStyle: ButtonStyle {
    var active: Bool = false

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? .secondary : .primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : (active ? 0.04 : 0.08)))
            )
    }
}
