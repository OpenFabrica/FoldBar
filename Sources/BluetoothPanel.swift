import CoreBluetooth
import IOBluetooth
import SwiftUI

private struct PairedDevice: Identifiable {
    let id: String
    let name: String
    let connected: Bool
    let battery: Int?
}

private final class PairedDeviceList: NSObject, ObservableObject, CBCentralManagerDelegate {
    enum Status {
        case idle, loading, denied, restricted, poweredOff, unavailable, ready
    }

    @Published private(set) var status = Status.idle
    @Published private(set) var devices: [PairedDevice] = []
    @Published private(set) var pending: String?
    @Published private(set) var message: String?
    private var manager: CBCentralManager?
    private let deviceQueue = DispatchQueue(label: "foldbar.bluetooth.devices", qos: .userInitiated)
    private var readingDevices = false
    // 电量缓存和同步 IOBluetooth / IOKit 调用仅在 deviceQueue 上访问。
    private var batteryLevels: [String: Int] = [:]
    private var batteryCacheDate = Date.distantPast
    private var batteryDevices = Set<String>()

    func switchConnection(_ row: PairedDevice) {
        guard pending == nil, status == .ready else { return }
        pending = row.id
        message = nil
        deviceQueue.async {
            let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]
            let device = paired?.first { $0.addressString == row.id }
            let status: IOReturn
            if let device, device.isConnected() == row.connected {
                status = row.connected ? device.closeConnection() : device.openConnection()
            } else {
                status = kIOReturnNotReady
            }
            DispatchQueue.main.async {
                self.pending = nil
                if status != kIOReturnSuccess {
                    self.message = Lf("操作未完成（%d）。请确认设备处于可连接状态。", Int(status))
                }
                self.refresh()
            }
        }
    }

    func refresh() {
        switch CBManager.authorization {
        case .denied:
            status = .denied
            return
        case .restricted:
            status = .restricted
            return
        default:
            break
        }

        if let manager {
            centralManagerDidUpdateState(manager)
        } else {
            status = .loading
            manager = CBCentralManager(delegate: self, queue: .main, options: [
                CBCentralManagerOptionShowPowerAlertKey: false
            ])
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            guard !readingDevices, pending == nil else { return }
            readingDevices = true
            deviceQueue.async {
                let snapshot = self.readDevices()
                DispatchQueue.main.async {
                    self.readingDevices = false
                    guard self.manager?.state == .poweredOn, CBManager.authorization == .allowedAlways,
                          self.pending == nil else { return }
                    self.devices = snapshot ?? []
                    self.status = snapshot == nil ? .unavailable : .ready
                }
            }
        case .unauthorized:
            status = CBManager.authorization == .restricted ? .restricted : .denied
        case .poweredOff:
            status = .poweredOff
        case .unknown, .resetting:
            status = .loading
        case .unsupported:
            status = .unavailable
        @unknown default:
            status = .unavailable
        }
    }

    private func readDevices() -> [PairedDevice]? {
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else { return nil }
        let rows = paired.compactMap { device -> (id: String, name: String, connected: Bool)? in
            guard let address = device.addressString else { return nil }
            return (address, device.name ?? address, device.isConnected())
        }
        let connected = Set(rows.filter(\.connected).map(\.id))
        let now = Date()
        if connected != batteryDevices || now.timeIntervalSince(batteryCacheDate) >= 30 {
            batteryLevels = connected.isEmpty ? [:] : HIDBattery.levelsByAddress()
            batteryDevices = connected
            batteryCacheDate = now
        }
        return rows.map { row in
            PairedDevice(id: row.id, name: row.name, connected: row.connected,
                         battery: HIDBattery.normalizedAddress(row.id).flatMap { batteryLevels[$0] })
        }.sorted { lhs, rhs in
            if lhs.connected != rhs.connected { return lhs.connected }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}

struct BluetoothPanel: View {
    var allowSwitching: Bool = true
    @StateObject private var list = PairedDeviceList()
    @State private var hoveredID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("已配对设备"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if list.status != .idle && list.status != .loading {
                    Button(action: list.refresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.07), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("刷新设备"))
                    .help(L("刷新设备"))
                }
            }
            .padding(.horizontal, 4)

            switch list.status {
            case .idle:
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("授权后可查看已配对设备与实时电量。"))
                        .font(.caption).foregroundStyle(.secondary)
                    Button(L("读取已配对设备"), action: list.refresh).controlSize(.small)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            case .loading:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取蓝牙状态…")).font(.callout).foregroundStyle(.secondary)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            case .ready:
                if list.devices.isEmpty {
                    Text(L("还没有已配对的设备。"))
                        .font(.callout).foregroundStyle(.secondary)
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                } else {
                    VStack(spacing: 2) {
                        ForEach(list.devices) { device in
                            HStack(spacing: 9) {
                                Circle()
                                    .fill(device.connected ? Color.accentColor : Color.primary.opacity(0.1))
                                    .frame(width: 24, height: 24)
                                    .overlay {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(device.connected ? .white : .primary)
                                    }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(device.name)
                                        .font(.system(size: 12.5, weight: device.connected ? .semibold : .regular))
                                        .lineLimit(1).truncationMode(.middle)
                                    Text(device.connected ? L("已连接") : L("未连接"))
                                        .font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if device.connected, let level = device.battery {
                                    Text("\(level)%")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                if allowSwitching {
                                    Button(device.connected ? L("断开") : L("连接")) { list.switchConnection(device) }
                                        .controlSize(.small)
                                        .disabled(list.pending != nil)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(hoveredID == device.id ? Color.primary.opacity(0.07) : .clear)
                            )
                            .onHover { inside in
                                if inside { hoveredID = device.id }
                                else if hoveredID == device.id { hoveredID = nil }
                            }
                        }
                    }
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                }
                if let message = list.message { Text(message).font(.caption).foregroundStyle(.orange) }
                BLEBatteryPanel()
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
            case .denied:
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("蓝牙访问已关闭。")).font(.callout)
                    Button(L("蓝牙隐私设置")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
                            NSWorkspace.shared.open(url)
                        }
                    }.controlSize(.small)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            case .restricted:
                Text(L("此 Mac 的管理策略限制了蓝牙访问。")).font(.callout).foregroundStyle(.secondary).padding(10)
            case .poweredOff:
                Text(L("蓝牙已关闭。")).font(.callout).foregroundStyle(.secondary).padding(10)
            case .unavailable:
                Text(L("当前无法读取蓝牙设备。")).font(.callout).foregroundStyle(.secondary).padding(10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            while !Task.isCancelled {
                if CBManager.authorization == .allowedAlways && list.pending == nil { list.refresh() }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }
}
