import Darwin
import Foundation
import SystemConfiguration

struct ActiveRoute {
    let interface: String
    let type: String

    static func current() -> Self? {
        // 双栈优先 IPv4。仅有 IPv6 默认路由时仍可采样。
        for version in ["IPv4", "IPv6"] {
            let state = SCDynamicStoreCopyValue(nil, "State:/Network/Global/\(version)" as CFString) as? [String: Any]
            guard let name = state?[kSCDynamicStorePropNetPrimaryInterface as String] as? String else { continue }
            if name.hasPrefix("utun") || name.hasPrefix("ipsec") { return Self(interface: name, type: "VPN") }
            let service = state?[kSCDynamicStorePropNetPrimaryService as String] as? String
            let configuration = service.flatMap {
                SCDynamicStoreCopyValue(nil, "Setup:/Network/Service/\($0)/Interface" as CFString) as? [String: Any]
            }
            let type = configuration?[kSCPropNetInterfaceType as String] as? String
            let label: String
            let hardware = configuration?[kSCPropNetInterfaceHardware as String] as? String
            if hardware == "AirPort" || type == "IEEE80211" { label = "Wi-Fi" }
            else if type == kSCValNetInterfaceTypeEthernet as String { label = L("以太网") }
            else { label = type ?? L("网络接口") }
            return Self(interface: name, type: label)
        }
        return nil
    }
}

final class TrafficSampler {
    private struct Counters {
        let interface: String
        let timestamp: TimeInterval
        let received: UInt64
        let sent: UInt64
    }

    private var baseline: Counters?
    private var history = RollingMinute()

    func reset() {
        baseline = nil
        history = RollingMinute()
    }

    func sample(at now: TimeInterval, route: ActiveRoute?) -> Reading {
        guard let route else {
            reset()
            return Reading(value: L("离线"), detail: L("没有默认网络接口"), level: 0, events: MetricEvents(connected: false))
        }
        let primary = route.interface
        let interfaceType = route.type
        let facts = [MetricFact(label: L("连接方式"), text: "\(interfaceType) · \(primary)")]
            + addresses(primary).map { MetricFact(label: $0.0, text: $0.1) }
        let events = MetricEvents(connected: true)
        var reading = Reading(value: "—", detail: Lf("正在采样 · %@", interfaceType), facts: facts, events: events)
        if let counters = counters(primary, now: now) {
            if let last = baseline, last.interface == primary, counters.received >= last.received,
               counters.sent >= last.sent, now > last.timestamp, now - last.timestamp < 60 {
                let seconds = now - last.timestamp
                let down = Double(counters.received - last.received) / seconds
                let up = Double(counters.sent - last.sent) / seconds
                history.record(at: now, down, up)
                let total = down + up
                let peak = history.points.map { $0.first + $0.second }.max() ?? 0
                reading = Reading(value: metricRate(total), detail: "↓ \(metricRate(down)) · ↑ \(metricRate(up))",
                                  level: peak > 0 ? total / peak : 0,
                                  facts: [.init(label: L("下载"), text: metricRate(down)), .init(label: L("上传"), text: metricRate(up))] + facts,
                                  history: history.points, events: events)
            } else { history = RollingMinute() }
            baseline = counters
        } else {
            baseline = nil
            history = RollingMinute()
            reading = Reading(value: "—", detail: L("暂时无法读取接口计数"), facts: facts, events: events)
        }
        return reading
    }

    /// NET_RT_IFLIST2 提供 64 位流量计数，避免高速传输时 32 位计数回绕。
    private func counters(_ interface: String, now: TimeInterval) -> Counters? {
        let index = if_nametoindex(interface)
        guard index > 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(index)]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: length)
        let status = bytes.withUnsafeMutableBytes { buffer in sysctl(&mib, UInt32(mib.count), buffer.baseAddress, &length, nil, 0) }
        guard status == 0 else { return nil }
        return bytes.withUnsafeBytes { buffer in
            var offset = 0
            while offset + 4 <= length {
                let count = Int(buffer.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard count >= 4, offset + count <= length else { return nil }
                if buffer[offset + 3] == RTM_IFINFO2, count >= MemoryLayout<if_msghdr2>.size {
                    let message = buffer.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if message.ifm_index == index {
                        return Counters(interface: interface, timestamp: now, received: message.ifm_data.ifi_ibytes, sent: message.ifm_data.ifi_obytes)
                    }
                }
                offset += count
            }
            return nil
        }
    }

    private func addresses(_ interface: String) -> [(String, String)] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return [] }
        defer { freeifaddrs(head) }
        var address = Optional(head)
        var result: [(String, String)] = []
        while let pointer = address {
            let entry = pointer.pointee
            address = entry.ifa_next
            guard String(cString: entry.ifa_name) == interface, let socket = entry.ifa_addr else { continue }
            let family = Int32(socket.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(socket, socklen_t(socket.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let text = host.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
                if !text.hasPrefix("fe80:") { result.append((family == AF_INET ? "IPv4" : "IPv6", text)) }
            }
        }
        return result
    }
}
