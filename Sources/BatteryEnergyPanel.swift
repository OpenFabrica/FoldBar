import SwiftUI

@MainActor
private final class BatteryEnergyControls: ObservableObject {
    static let shared = BatteryEnergyControls()
    @Published private(set) var profiles: [BatteryEnergySettings.Profile] = []
    @Published private(set) var busy = false
    @Published private(set) var failed = false

    func refresh() async {
        guard !busy else { return }
        let profiles = await Task.detached(priority: .utility) { BatteryEnergySettings.read() }.value
        guard !Task.isCancelled, !busy, let profiles else { return }
        self.profiles = profiles
    }

    func select(_ mode: BatteryEnergyMode, for source: BatteryPowerSource) {
        guard !busy, profiles.first(where: { $0.source == source })?.mode != mode else { return }
        busy = true
        failed = false
        Task {
            let result = await Task.detached(priority: .userInitiated) { BatteryEnergySettings.set(mode, for: source) }.value
            if let result { profiles = result }
            failed = result == nil
            busy = false
        }
    }
}

/// 当前读数来自系统保存的两套供电设置。菜单在系统确认写入后更新。
struct BatteryEnergyPanel: View {
    let lowPower: Bool?
    @ObservedObject private var controls = BatteryEnergyControls.shared

    var body: some View {
        Group {
            if !controls.profiles.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("能耗模式"))
                            .font(.system(size: 12.5, weight: .semibold))
                        if controls.busy { ProgressView().controlSize(.small) }
                    }
                    ForEach(controls.profiles) { profile in
                        HStack {
                            Text(profile.source.title).foregroundStyle(.secondary)
                            Spacer()
                            Picker(profile.source.title, selection: Binding(
                                get: { profile.mode }, set: { controls.select($0, for: profile.source) }
                            )) {
                                ForEach(profile.available, id: \.self) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                            .disabled(controls.busy)
                        }
                        .font(.system(size: 12.5))
                    }
                    if controls.failed {
                        Text(L("无法更改能耗模式，可在系统电池设置中调整。"))
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                .padding(12)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            } else if let lowPower {
                HStack {
                    Text(L("低电量模式")).foregroundStyle(.secondary)
                    Spacer()
                    Text(lowPower ? L("已开启") : L("已关闭")).fontWeight(.medium)
                }
                .font(.system(size: 12.5))
                .padding(12)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .task {
            while !Task.isCancelled {
                await controls.refresh()
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
            }
        }
    }
}
