import CoreBluetooth
import IOKit
import SwiftUI

enum HIDBattery {
    static func levelsByAddress() -> [String: Int] {
        var levels: [String: Int] = [:]
        for service in ["AppleDeviceManagementHIDEventService", "AppleBluetoothHIDKeyboard", "AppleBluetoothHIDMouse"] {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(service), &iterator) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }
            while case let entry = IOIteratorNext(iterator), entry != 0 {
                defer { IOObjectRelease(entry) }
                var properties: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                      let values = properties?.takeRetainedValue() as? [String: Any],
                      let level = values["BatteryPercent"] as? Int, (0...100).contains(level) else { continue }
                for key in ["DeviceAddress", "SerialNumber"] {
                    if let address = values[key] as? String,
                       let normalized = normalizedAddress(address) { levels[normalized] = level }
                }
            }
        }
        return levels
    }

    static func normalizedAddress(_ address: String) -> String? {
        let hex = address.lowercased().filter { $0 != ":" && $0 != "-" }
        return hex.count == 12 && hex.allSatisfy(\.isHexDigit) ? hex : nil
    }
}

private final class BLEBatteryRead: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    struct Result: Identifiable {
        let id: UUID
        let name: String
        var value: String
    }
    @Published private(set) var results: [Result] = []
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    private let service = CBUUID(string: "180F")
    private let characteristic = CBUUID(string: "2A19")
    private var manager: CBCentralManager?
    private var active: [UUID: CBPeripheral] = [:]
    private var timeout: DispatchWorkItem?

    func read() {
        guard !busy, CBManager.authorization == .allowedAlways else { return }
        results = []
        message = nil
        busy = true
        if let manager { centralManagerDidUpdateState(manager) }
        else { manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false]) }
        guard busy else { return }
        let task = DispatchWorkItem { [weak self] in self?.stop(reason: L("读取超时")) }
        timeout = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: task)
    }

    func stop(reason: String? = nil) {
        timeout?.cancel()
        timeout = nil
        for peripheral in active.values {
            peripheral.delegate = nil
            manager?.cancelPeripheralConnection(peripheral)
        }
        active.removeAll()
        if let reason {
            if results.isEmpty { message = reason }
            for i in results.indices where results[i].value == L("读取中…") { results[i].value = reason }
        }
        busy = false
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard busy else { return }
        if central.state == .unknown || central.state == .resetting { return }
        guard central.state == .poweredOn else { stop(reason: L("蓝牙不可用")); return }
        guard active.isEmpty else { return }
        let devices = central.retrieveConnectedPeripherals(withServices: [service])
        guard !devices.isEmpty else {
            message = L("已连接设备中，没有设备公开标准低功耗蓝牙电量服务。")
            stop()
            return
        }
        for peripheral in devices {
            active[peripheral.identifier] = peripheral
            results.append(Result(id: peripheral.identifier, name: peripheral.name ?? L("蓝牙设备"), value: L("读取中…")))
            peripheral.delegate = self
            central.connect(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard active[peripheral.identifier] != nil else { return }
        peripheral.discoverServices([service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        finish(peripheral, L("无法读取"))
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        finish(peripheral, L("连接已断开"))
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let battery = peripheral.services?.first(where: { $0.uuid == service }) else {
            finish(peripheral, L("未提供电量"))
            return
        }
        peripheral.discoverCharacteristics([characteristic], for: battery)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let level = service.characteristics?.first(where: { $0.uuid == characteristic && $0.properties.contains(.read) }) else {
            finish(peripheral, L("未提供可读电量"))
            return
        }
        peripheral.readValue(for: level)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == self.characteristic, error == nil, let value = characteristic.value?.first, value <= 100 else {
            finish(peripheral, L("无法读取"))
            return
        }
        finish(peripheral, "\(value)%")
    }

    private func finish(_ peripheral: CBPeripheral, _ value: String) {
        guard active.removeValue(forKey: peripheral.identifier) != nil else { return }
        if let i = results.firstIndex(where: { $0.id == peripheral.identifier }) { results[i].value = value }
        peripheral.delegate = nil
        manager?.cancelPeripheralConnection(peripheral)
        if active.isEmpty { stop() }
    }
}

struct BLEBatteryPanel: View {
    @StateObject private var battery = BLEBatteryRead()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(battery.busy ? L("正在读取电量…") : L("读取已连接低功耗设备电量"), action: battery.read)
                .disabled(battery.busy)
            if let message = battery.message { Text(message).font(.caption).foregroundStyle(.secondary) }
            ForEach(battery.results) { result in
                HStack {
                    Text(result.name).lineLimit(1)
                    Spacer()
                    Text(result.value).monospacedDigit()
                }.font(.caption)
            }
        }
        .onDisappear { battery.stop() }
    }
}
