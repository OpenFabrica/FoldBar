import SwiftUI

struct FoldTour: View {
    @ObservedObject var state: BarState
    var finish: () -> Void = { NSApp.keyWindow?.performClose(nil) }
    @State private var step = 0
    @State private var expanded = false
    @State private var placement = false
    @State private var metric = Metric.battery
    @State private var palette = Palette.aurora
    @State private var event = 0
    @State private var details = true
    @State private var activeProfile = 0

    private let pages = [
        ("三项读数，一个图标", "外环、中心与底条各代表一项实时状态。点击菜单栏图标，即可打开完整的系统总览。"),
        ("给菜单栏留些空间", "按住 ⌘，将折栏拖到控制中心旁边。先在这里试试移动后的菜单栏布局。"),
        ("悬停展开", "将指针停留在图标上，或点一下图标，即时展开为三个独立状态入口。"),
        ("自由搭配槽位", "试着更换中心指标。外环、中心与底条都可以在设置中随心组合。"),
        ("定制你的风格", "切换 9 套配色方案与渐变外环，深浅外观同样清晰精致。"),
        ("留意状态变化", "接入电源、切换音频、加入 Wi-Fi 或挂载磁盘时，菜单栏会短暂提示。"),
        ("一目了然的系统总览", "自由开关每行的第二行详情、调整排序，并随时查看各指标的实时详情。"),
        ("一键切换配置方案", "在日常、工作与专注之间即时切换三槽组合，也可以保存属于你的方案。")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("折栏导览"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.4)
                Spacer()
                Text("\(step + 1) / \(pages.count)")
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L(pages[step].0))
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                Text(L(pages[step].1))
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 16) { demo }
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 190)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.primary.opacity(0.07), lineWidth: 0.5)
                )

            Spacer(minLength: 0)

            HStack {
                Button(L("上一步")) { withAnimation(.snappy) { step -= 1 } }
                    .disabled(step == 0)

                Spacer()

                HStack(spacing: 6) {
                    ForEach(pages.indices, id: \.self) { index in
                        Circle()
                            .fill(index == step ? Color.accentColor : Color.primary.opacity(0.18))
                            .frame(width: index == step ? 7 : 5.5, height: index == step ? 7 : 5.5)
                            .onTapGesture { withAnimation(.snappy) { step = index } }
                    }
                }

                Spacer()

                Button(step == pages.count - 1 ? L("完成") : L("下一步")) {
                    if step == pages.count - 1 { finish() }
                    else { withAnimation(.snappy) { step += 1 } }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 34)
        .padding(.bottom, 22)
        .frame(minWidth: 380, idealWidth: 520, maxWidth: .infinity, minHeight: 400, maxHeight: .infinity)
        .id(state.config.language)
    }

    @ViewBuilder private var demo: some View {
        switch step {
        case 0:
            picture(state.config, side: 68)
            HStack(spacing: 22) {
                ForEach(Slot.allCases) { slot in
                    VStack(spacing: 2) {
                        Text(slot.title).font(.caption).foregroundStyle(.secondary)
                        Text(state.config.assignment[slot].title).font(.system(size: 13, weight: .semibold))
                    }
                }
            }
        case 1:
            HStack(spacing: 12) {
                if !placement { picture(state.config, side: 24) }
                Text(L("访达")).font(.callout.bold())
                Spacer()
                Image(systemName: "wifi")
                if placement { picture(state.config, side: 24) }
                Image(systemName: "switch.2")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.background, in: Capsule())
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)

            Button(placement ? L("移回原位") : L("移到控制中心旁")) { withAnimation(.snappy) { placement.toggle() } }
                .controlSize(.small)
        case 2:
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack(spacing: 14) {
                    if expanded {
                        ForEach(Slot.allCases) { slot in
                            let value = state.config.assignment[slot]
                            Label(value.title, systemImage: value.symbol)
                                .font(.system(size: 13, weight: .semibold))
                        }
                    } else {
                        picture(state.config, side: 44)
                    }
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 56)
            }
            .buttonStyle(.plain)
            .background(.background, in: Capsule())
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
            .accessibilityLabel(expanded ? L("收合示例图标") : L("展开示例图标"))
            .onHover { hover in withAnimation(.snappy) { expanded = hover } }
        case 3:
            picture(demoConfig, side: 64)
            Picker(L("中心指标"), selection: $metric) {
                ForEach(Metric.allCases.filter(Slot.center.accepts), id: \.self) { Text($0.title).tag($0) }
            }
            .frame(maxWidth: 215)
        case 4:
            picture(demoConfig, side: 68)
            HStack(spacing: 10) {
                ForEach(Palette.allCases.filter { $0 != .auto && $0 != .mono }, id: \.self) { color in
                    Button { palette = color } label: {
                        Circle()
                            .fill(LinearGradient(colors: color.colors.map(Color.init(nsColor:)), startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 24, height: 24)
                            .overlay {
                                if color == palette {
                                    Image(systemName: "checkmark").foregroundStyle(.white).font(.caption2.bold())
                                }
                            }
                            .padding(2)
                            .overlay {
                                if color == palette { Circle().stroke(Color.accentColor, lineWidth: 1.5) }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(color.title)
                    .help(color.title)
                }
            }
        case 5:
            let sample = Moment.previewSamples[event % Moment.previewSamples.count]
            HStack(spacing: 14) {
                Image(nsImage: Indicator.momentImage(moment: sample, config: state.config))
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(width: 48, height: 48)
                Text(sample.text)
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(.background, in: Capsule())
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
            Button(L("模拟下一次变化")) { withAnimation(.snappy) { event = (event + 1) % Moment.previewSamples.count } }
                .controlSize(.small)
        case 6:
            HStack(spacing: 11) {
                Circle()
                    .fill(Color.primary.opacity(0.11))
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemName: "memorychip")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(L("内存")).font(.system(size: 13, weight: .medium))
                    if details { Text(L("已用 12.0 GB / 24.0 GB")).foregroundStyle(.secondary).font(.system(size: 11.5)) }
                }
                Spacer()
                Text("50%").font(.system(size: 13, weight: .medium)).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(11)
            .background(.background, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .shadow(color: .black.opacity(0.05), radius: 5, y: 2)

            Toggle(L("显示第二行详情"), isOn: $details).toggleStyle(.switch)
        default:
            let profiles = Profile.starters(state.config.assignment)
            picture(demoConfig, side: 62)
            HStack(spacing: 8) {
                ForEach(profiles.indices, id: \.self) { i in
                    let active = activeProfile == i
                    Button {
                        withAnimation(.snappy) { activeProfile = i }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: profiles[i].symbol).font(.system(size: 13.5, weight: .medium))
                            Text(profiles[i].displayName).font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(active ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(active ? Color.accentColor : Color.primary.opacity(0.08))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(Slot.allCases.map { profiles[activeProfile].assignment[$0].title }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var demoConfig: Configuration {
        var config = state.config
        if step == 3 { config.assignment[.center] = metric }
        if step == 4 {
            config.appearance.palette = palette
            config.appearance.ring = .gradient
        }
        if step == pages.count - 1 { config.assignment = Profile.starters(state.config.assignment)[activeProfile].assignment }
        return config
    }

    private func picture(_ config: Configuration, side: CGFloat = 62) -> some View {
        Image(nsImage: Indicator.image(config: config, readings: state.readings, preview: 0.75))
            .resizable().interpolation(.high).scaledToFit().frame(width: side, height: side)
            .accessibilityLabel(L("三槽图标预览"))
    }
}
