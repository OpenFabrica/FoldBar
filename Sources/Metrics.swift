import AudioToolbox
import CoreAudio
import CoreBluetooth
import CoreGraphics
import CoreWLAN
import Darwin
import Foundation
import IOBluetooth
import IOKit.ps
import Network
import SystemConfiguration

enum Metric: String, CaseIterable {
    case cpu, memory, battery, wifi, disk, volume, bluetooth, display, network

    var title: String {
        switch self {
        case .cpu: return L("CPU")
        case .memory: return L("内存")
        case .battery: return L("电池")
        case .wifi: return L("Wi-Fi")
        case .disk: return L("磁盘")
        case .volume: return L("音量")
        case .bluetooth: return L("蓝牙")
        case .display: return L("显示器")
        case .network: return L("网络活动")
        }
    }

    var symbol: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .battery: return "battery.100"
        case .wifi: return "wifi"
        case .disk: return "internaldrive"
        case .volume: return "speaker.wave.2"
        case .bluetooth: return "dot.radiowaves.left.and.right"
        case .display: return "display"
        case .network: return "arrow.up.arrow.down"
        }
    }
}

struct MetricEvents {
    var pluggedIn: Bool?
    var charging: Bool?
    var fullyCharged: Bool?
    var lowPower: Bool?
    var externalVolumes: Set<String>?
    var networkName: String?
    var connected: Bool?
    var outputName: String?
    var muted: Bool?
}

struct GraphSample {
    let timestamp: TimeInterval
    let first: Double
    let second: Double
}

struct MetricFact: Identifiable {
    var id: String { label }
    let label: String
    let text: String
    var fraction: Double? = nil
}

struct Reading {
    let value: String
    let detail: String
    var level: Double? = nil
    var facts: [MetricFact] = []
    var history: [GraphSample] = []
    var events = MetricEvents()
}

func metricPercent(_ fraction: Double) -> String {
    "\(Int((min(1, max(0, fraction)) * 100).rounded()))%"
}

func metricBytes(_ count: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
}

func metricRate(_ speed: Double) -> String {
    if speed < 1000 { return String(format: "%.0f B/s", speed) }
    if speed < 1_000_000 { return String(format: "%.1f KB/s", speed / 1_000) }
    return String(format: "%.1f MB/s", speed / 1_000_000)
}

/// 历史按实际时间保留，睡眠或长时间暂停后重新建立基线。
struct RollingMinute {
    private(set) var points: [GraphSample] = []
    mutating func record(at now: TimeInterval, _ first: Double, _ second: Double = 0) {
        points.removeAll { $0.timestamp < now - 60 }
        points.append(GraphSample(timestamp: now, first: first, second: second))
    }
}

/// 读取无线链路状态，无需访问受位置权限保护的网络名称。
struct WiFiStatus: Equatable {
    let powered: Bool
    let connected: Bool?

    init(_ interface: CWInterface) {
        powered = interface.powerOn()
        guard powered else { connected = false; return }
        guard let name = interface.interfaceName else { connected = nil; return }
        let key = "State:/Network/Interface/\(name)/Link" as CFString
        let state = SCDynamicStoreCopyValue(nil, key) as? [String: Any]
        connected = state?[kSCPropNetLinkActive as String] as? Bool
    }
}

/// 系统网络路径只说明该接口能否路由；计费属性也不足以单独识别手机热点。
private final class WiFiPathObserver {
    struct State {
        let satisfied: Bool
        let expensive: Bool

        var label: String? {
            if !satisfied { return L("无可用互联网路径") }
            return expensive ? L("计费 Wi-Fi · 可能是个人热点") : nil
        }
    }

    private let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
    private let queue = DispatchQueue(label: "foldbar.metrics.wifi-path")
    private var latest: State?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.latest = State(satisfied: path.status == .satisfied, expensive: path.isExpensive)
        }
        monitor.start(queue: queue)
    }

    var snapshot: State? { queue.sync { latest } }
    deinit { monitor.cancel() }
}

/// 调用方在专用串行队列采样，再把不可变的采样结果交给 UI。
final class Monitor {
    private var previousTicks: [UInt32]?
    private var lastCPUTime = 0.0
    private var cpuMinute = RollingMinute()
    private let network = TrafficSampler()
    private var wifiPath: WiFiPathObserver?
    private lazy var wifiClient = CWWiFiClient.shared()
    private var cache: [Metric: (time: TimeInterval, reading: Reading)] = [:]

    func invalidateCache() {
        cache.removeAll()
    }

    func sample() -> [Metric: Reading] {
        sample(metrics: Set(Metric.allCases))
    }

    /// 仅返回本轮请求的指标。暂停 CPU 或网络采样会清空基线，恢复时等待第二次读数。
    func sample(metrics: Set<Metric>) -> [Metric: Reading] {
        if cache[.cpu] != nil && !metrics.contains(.cpu) {
            previousTicks = nil
            cpuMinute = RollingMinute()
        }
        if cache[.network] != nil && !metrics.contains(.network) { network.reset() }
        if !metrics.contains(.wifi) { wifiPath = nil }
        cache = cache.filter { metrics.contains($0.key) }
        let now = Date().timeIntervalSinceReferenceDate
        let due = metrics.filter { metric in
            guard let entry = cache[metric] else { return true }
            let age = now - entry.time
            return age < 0 || age >= metric.minimumSamplingInterval
        }
        let route = due.contains(.network) || due.contains(.wifi) ? ActiveRoute.current() : nil
        for metric in due {
            let reading: Reading
            switch metric {
            case .cpu: reading = cpu(now)
            case .memory: reading = memory()
            case .battery: reading = battery()
            case .wifi:
                if wifiPath == nil { wifiPath = WiFiPathObserver() }
                reading = wifi(wifiClient.interface(), route: route)
            case .disk: reading = disk()
            case .volume: reading = volume()
            case .bluetooth: reading = bluetooth()
            case .display: reading = displays()
            case .network: reading = network.sample(at: now, route: route)
            }
            cache[metric] = (now, reading)
        }
        return cache.mapValues(\.reading)
    }

    private func unavailable(_ reason: String) -> Reading {
        Reading(value: "—", detail: reason)
    }

    private func cpu(_ now: TimeInterval) -> Reading {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: load) / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return unavailable(L("无法读取处理器状态")) }
        let ticks = [load.cpu_ticks.0, load.cpu_ticks.1, load.cpu_ticks.2, load.cpu_ticks.3]
        defer { previousTicks = ticks; lastCPUTime = now }
        guard let previousTicks, now >= lastCPUTime, now - lastCPUTime < 60 else {
            cpuMinute = RollingMinute()
            return unavailable(L("正在采样"))
        }
        let delta = zip(ticks, previousTicks).map { Double($0 &- $1) }
        let total = delta.reduce(0, +)
        guard total > 0 else { return unavailable(L("等待下一次采样")) }
        let user = (delta[Int(CPU_STATE_USER)] + delta[Int(CPU_STATE_NICE)]) / total
        let system = delta[Int(CPU_STATE_SYSTEM)] / total
        let busy = min(1, user + system)
        cpuMinute.record(at: now, busy)
        let process = ProcessInfo.processInfo
        let thermal: String
        switch process.thermalState {
        case .nominal: thermal = L("正常")
        case .fair: thermal = L("略高")
        case .serious: thermal = L("较高")
        case .critical: thermal = L("过热")
        @unknown default: thermal = L("未知")
        }
        var averages = [Double](repeating: 0, count: 3)
        let loadText = getloadavg(&averages, 3) == 3
            ? averages.map { String(format: "%.2f", $0) }.joined(separator: " / ") : "—"
        let uptime = Int(process.systemUptime / 60)
        return Reading(value: metricPercent(busy), detail: Lf("用户 %@ · 系统 %@", metricPercent(user), metricPercent(system)), level: busy,
                       facts: [.init(label: L("用户"), text: metricPercent(user)), .init(label: L("系统使用"), text: metricPercent(system)),
                               .init(label: L("空闲"), text: metricPercent(1 - busy)), .init(label: L("逻辑核心"), text: Lf("%d 核", process.activeProcessorCount)),
                               .init(label: L("负载 · 1 / 5 / 15 分钟"), text: loadText),
                               .init(label: L("温度状态"), text: thermal), .init(label: L("开机时长"), text: Lf("%d 天 %d 小时 %d 分", uptime / 1440, uptime / 60 % 24, uptime % 60))],
                       history: cpuMinute.points)
    }

    private func memory() -> Reading {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        guard status == KERN_SUCCESS, total > 0 else { return unavailable(L("无法读取内存状态")) }
        let page = Int64(getpagesize())
        // 匿名页扣掉可清除页后估算应用占用；文件支持页与可清除页归入缓存。
        let app = max(0, Int64(vm.internal_page_count) - Int64(vm.purgeable_count)) * page
        let wired = Int64(vm.wire_count) * page
        let compressed = Int64(vm.compressor_page_count) * page
        let cached = (Int64(vm.external_page_count) + Int64(vm.purgeable_count)) * page
        let used = min(total, app + wired + compressed)
        let fraction = Double(used) / Double(total)
        let items: [(String, Int64)] = [(L("应用内存（估算）"), app), (L("锁定内存"), wired), (L("压缩内存"), compressed), (L("缓存文件"), cached)]
        let facts = items.map { MetricFact(label: $0.0, text: metricBytes($0.1), fraction: Double($0.1) / Double(total)) }
        return Reading(value: metricPercent(fraction), detail: "\(metricBytes(used)) / \(metricBytes(total))",
                       level: fraction, facts: facts + [.init(label: L("物理内存"), text: metricBytes(total))])
    }

    private func battery() -> Reading {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return unavailable(L("无法读取电源状态")) }
        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            guard let current = info[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = info[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { return unavailable(L("电池容量未知")) }
            let plugged = info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let charging = info[kIOPSIsChargingKey] as? Bool == true
            let full = info[kIOPSIsChargedKey] as? Bool ?? (current >= maximum)
            let low = ProcessInfo.processInfo.isLowPowerModeEnabled
            let fraction = min(1, max(0, Double(current) / Double(maximum)))
            let summary = charging ? L("正在充电") : (plugged ? (full ? L("已充满") : L("已接入电源")) : L("电池供电"))
            var facts = [MetricFact(label: L("电源来源"), text: plugged ? L("电源适配器") : L("内置电池")),
                         .init(label: L("低电量模式"), text: low ? L("已开启") : L("已关闭"))]
            if charging || !plugged {
                let minutes = info[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
                let time = minutes.flatMap { $0 >= 0 ? Lf("%d 小时 %d 分", $0 / 60, $0 % 60) : nil }
                facts.append(.init(label: charging ? L("预计充满") : L("预计可用"), text: time ?? L("估算中")))
            }
            let registry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
            if registry != IO_OBJECT_NULL {
                defer { IOObjectRelease(registry) }
                let data = IORegistryEntryCreateCFProperty(registry, "BatteryData" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any]
                func number(_ key: String) -> Int? {
                    let direct = IORegistryEntryCreateCFProperty(registry, key as CFString, kCFAllocatorDefault, 0)?
                        .takeRetainedValue() as? NSNumber
                    return (direct ?? data?[key] as? NSNumber)?.intValue
                }
                if let design = number("DesignCapacity"), design > 0,
                   let actual = number("NominalChargeCapacity") ?? number("AppleRawMaxCapacity"), actual > 0 {
                    facts.append(.init(label: L("最大容量（估算）"), text: metricPercent(Double(actual) / Double(design))))
                }
                if let cycles = number("CycleCount") { facts.append(.init(label: L("循环次数"), text: "\(cycles)")) }
            }
            return Reading(value: metricPercent(fraction), detail: summary, level: fraction, facts: facts,
                           events: MetricEvents(pluggedIn: plugged, charging: charging, fullyCharged: full, lowPower: low))
        }
        return unavailable(L("未检测到内置电池"))
    }

    private func wifi(_ interface: CWInterface?, route: ActiveRoute?) -> Reading {
        guard let interface, interface.interfaceName != nil else { return unavailable(L("未检测到无线网卡")) }
        let suffix = route?.type == L("以太网") ? L(" · 正使用以太网") : ""
        let status = WiFiStatus(interface)
        guard status.powered else { return Reading(value: L("关闭"), detail: L("Wi-Fi 已关闭") + suffix, level: 0) }
        guard let active = status.connected else { return unavailable(L("Wi-Fi 已开启 · 连接状态未知")) }
        guard active else { return Reading(value: L("未连接"), detail: L("Wi-Fi 已开启") + suffix, level: 0, events: MetricEvents(connected: false)) }
        let signal = interface.rssiValue()
        let ssid = interface.ssid()
        let path = wifiPath?.snapshot
        let signalText = signal < 0 ? Lf("信号强度 %d dBm", signal) : L("无线链路已连接")
        let detail = [path?.label, signalText].compactMap { $0 }.joined(separator: " · ") + suffix
        let title = ssid ?? (path?.satisfied == false ? L("无互联网路径") : L("已连接"))
        return Reading(value: title, detail: detail, level: signal < 0 ? min(1, max(0, Double(signal + 95) / 55)) : nil,
                       events: MetricEvents(networkName: ssid, connected: true))
    }

    private func disk() -> Reading {
        let manager = FileManager.default
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityKey, .volumeTotalCapacityKey, .volumeNameKey, .volumeIsInternalKey, .volumeIsLocalKey, .volumeIsEjectableKey]
        let root = URL(fileURLWithPath: "/")
        let mounted = manager.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes)
        let locations = [root] + (mounted ?? []).filter { $0.path != "/" }
        var facts: [MetricFact] = []
        var external = Set<String>()
        var complete = mounted != nil
        var reading = unavailable(L("启动卷容量未知"))
        for location in locations {
            guard let volume = try? location.resourceValues(forKeys: keys) else {
                complete = false
                continue
            }
            let name = volume.volumeName ?? location.lastPathComponent
            if volume.volumeIsLocal == true, volume.volumeIsInternal == false || volume.volumeIsEjectable == true {
                external.insert(location.lastPathComponent)
            } else if volume.volumeIsLocal == nil || (volume.volumeIsLocal == true && volume.volumeIsInternal == nil) {
                complete = false
            }
            guard let free = volume.volumeAvailableCapacity, let total = volume.volumeTotalCapacity, total > 0, free >= 0 else { continue }
            let used = min(1, max(0, 1 - Double(free) / Double(total)))
            let summary = Lf("可用 %@ / %@", metricBytes(Int64(free)), metricBytes(Int64(total)))
            if location == root { reading = Reading(value: metricPercent(used), detail: Lf("可用 %@", metricBytes(Int64(free))), level: used) }
            facts.append(.init(label: location == root ? Lf("%@ · 启动卷", name) : name, text: summary, fraction: used))
        }
        reading.facts = facts
        reading.events.externalVolumes = complete ? external : nil
        return reading
    }

    private func volume() -> Reading {
        var device = AudioDeviceID(kAudioObjectUnknown)
        guard readAudio(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                        scope: kAudioObjectPropertyScopeGlobal, into: &device), device != kAudioObjectUnknown
        else { return unavailable(L("未检测到输出设备")) }
        var name: Unmanaged<CFString>?
        var property = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal,
                                                  mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout.size(ofValue: name))
        let hasName = AudioObjectGetPropertyData(device, &property, 0, nil, &size, &name) == noErr
        let output = hasName ? name?.takeRetainedValue() as String? : nil
        var mute: UInt32 = 0
        let hasMute = readAudio(device, kAudioDevicePropertyMute, into: &mute)
        let events = MetricEvents(outputName: output, muted: hasMute ? mute != 0 : nil)
        if hasMute && mute != 0 { return Reading(value: L("静音"), detail: output ?? L("默认输出设备"), level: 0, events: events) }
        var level: Float32 = 0
        if readAudio(device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, into: &level)
            || readAudio(device, kAudioDevicePropertyVolumeScalar, into: &level) {
            return Reading(value: metricPercent(Double(level)), detail: output ?? L("默认输出设备"), level: Double(level), events: events)
        }
        return Reading(value: L("设备调节"), detail: output ?? L("输出设备自行控制音量"), events: events)
    }

    private func readAudio<T: BitwiseCopyable>(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                              scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
                                              into value: inout T) -> Bool {
        var property = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &property) else { return false }
        return withUnsafeMutableBytes(of: &value) { buffer in
            guard let address = buffer.baseAddress else { return false }
            var size = UInt32(buffer.count)
            return AudioObjectGetPropertyData(device, &property, 0, nil, &size, address) == noErr && size == buffer.count
        }
    }

    private func bluetooth() -> Reading {
        switch CBManager.authorization {
        case .notDetermined: return unavailable(L("打开蓝牙详情可授权读取"))
        case .denied: return unavailable(L("蓝牙访问已关闭"))
        case .restricted: return unavailable(L("蓝牙访问受限"))
        case .allowedAlways: break
        @unknown default: return unavailable(L("蓝牙权限未知"))
        }
        guard let controller = IOBluetoothHostController.default() else { return unavailable(L("未检测到蓝牙控制器")) }
        guard controller.powerState == kBluetoothHCIPowerStateON else { return Reading(value: L("关闭"), detail: L("蓝牙电源已关闭"), level: 0) }
        guard let devices = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else { return unavailable(L("暂时无法读取蓝牙设备")) }
        let connected = devices.filter { $0.isConnected() }
        let value = connected.isEmpty ? L("未连接") : (connected.count == 1 ? L("已连接") : Lf("%d 台已连接", connected.count))
        let detail = connected.first?.name ?? (devices.isEmpty ? L("无已配对设备") : Lf("已配对 %d 台", devices.count))
        return Reading(value: value, detail: detail,
                       level: connected.isEmpty ? 0 : 1, events: MetricEvents(connected: !connected.isEmpty))
    }

    private func displays() -> Reading {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return unavailable(L("未检测到显示器")) }
        let id = CGMainDisplayID()
        let w = CGDisplayPixelsWide(id)
        let h = CGDisplayPixelsHigh(id)
        return Reading(value: Lf("%d 台", Int(count)), detail: Lf("主屏 %d × %d", w, h))
    }
}

private extension Metric {
    var minimumSamplingInterval: TimeInterval {
        switch self {
        // 主调度器控制差分指标的节拍；音量和无线状态保持跟手。
        case .cpu, .network: return 0
        case .wifi, .volume: return 2
        case .memory, .disk: return 5
        case .bluetooth, .battery: return 10
        case .display: return 30
        }
    }
}
