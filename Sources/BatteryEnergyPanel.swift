import SwiftUI

@MainActor
private final class BatteryEnergyControls: ObservableObject {
    static let shared = BatteryEnergyControls()
    @Published private(set) var profiles: [BatteryEnergySettings.Profile] = []
    @Published private(set) var busy = false
    @Published private(set) var failed = false

    @Published private(set) var pending: (mode: BatteryEnergyMode, source: BatteryPowerSource)?
    private var selectionRevision = 0

    func refresh() async {
        guard !busy else { return }
        let revision = selectionRevision
        let profiles = await Task.detached(priority: .utility) { BatteryEnergySettings.read() }.value
        guard !Task.isCancelled, revision == selectionRevision, !busy, let profiles else { return }
        self.profiles = profiles
    }

    func select(_ mode: BatteryEnergyMode, for source: BatteryPowerSource) {
        guard !busy, profiles.first(where: { $0.source == source })?.mode != mode else { return }
        apply(mode, for: source, enableFirst: false)
    }

    func enableAndApply() {
        guard !busy, let pending else { return }
        apply(pending.mode, for: pending.source, enableFirst: true)
    }

    private func apply(_ mode: BatteryEnergyMode, for source: BatteryPowerSource, enableFirst: Bool) {
        selectionRevision += 1
        busy = true
        failed = false
        pending = nil
        Task {
            defer { busy = false }
            if enableFirst {
                let setup = await Task.detached(priority: .userInitiated) {
                    BatteryEnergySettings.enablePasswordlessSwitching()
                }.value
                switch setup {
                case .enabled: break
                case .cancelled: return
                case .failed: failed = true; return
                }
            }
            let result = await Task.detached(priority: .userInitiated) {
                BatteryEnergySettings.set(mode, for: source)
            }.value
            switch result {
            case .applied(let updated): profiles = updated
            case .needsSetup:
                if enableFirst { failed = true } else { pending = (mode, source) }
            case .failed: failed = true
            }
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
                    if let pending = controls.pending {
                        Text(L10n.format("启用后，此账户下的应用可免密调整能耗模式。待应用：%@ · %@。",
                                         pending.source.title, pending.mode.title))
                            .font(.caption).foregroundStyle(.secondary)
                        Button(L("启用免密切换…")) { controls.enableAndApply() }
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
