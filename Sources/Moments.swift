import Foundation

enum MomentKind: Equatable {
    case pluggedIn(Double)
    case unplugged(Double)
    case fullyCharged
    case lowBattery(Int)
    case lowPower(Bool)
    case audioOutput(isAirPods: Bool)
    case volume(Double, muted: Bool)
    case disk(mounted: Bool)
    case network(connected: Bool)
    case wifi
}

struct Moment: Equatable {
    let text: String
    let symbol: String
    let kind: MomentKind

    init(text: String, symbol: String, kind: MomentKind = .wifi) {
        self.text = text
        self.symbol = symbol
        self.kind = kind
    }

    static var previewSamples: [Moment] {
        [
            Moment(text: L("已接入电源"), symbol: "powerplug", kind: .pluggedIn(0.76)),
            Moment(text: L("AirPods Pro 已连接"), symbol: "airpodspro", kind: .audioOutput(isAirPods: true)),
            Moment(text: L("音量 68%"), symbol: "speaker.wave.2", kind: .volume(0.68, muted: false)),
            Moment(text: L("电量剩余 10%"), symbol: "battery.25", kind: .lowBattery(10))
        ]
    }
}

enum Moments {
    static func change(from old: [Metric: Reading], to new: [Metric: Reading]) -> Moment? {
        guard !old.isEmpty else { return nil }
        let power = new[.battery]?.events
        let was = old[.battery]?.events
        func changed<T: Equatable>(_ previous: T?, _ current: T?) -> Bool {
            guard let previous, let current else { return false }
            return previous != current
        }
        if changed(was?.pluggedIn, power?.pluggedIn) {
            let plugged = power?.pluggedIn == true
            let level = new[.battery]?.level ?? 0.75
            return .init(
                text: plugged ? L("已接入电源") : L("已拔下电源"),
                symbol: "powerplug",
                kind: plugged ? .pluggedIn(level) : .unplugged(level)
            )
        }
        if changed(was?.fullyCharged, power?.fullyCharged), power?.fullyCharged == true {
            return .init(text: L("电池已充满"), symbol: "battery.100", kind: .fullyCharged)
        }
        if let before = old[.battery]?.level, let after = new[.battery]?.level,
           [0.1, 0.2].contains(where: { before > $0 && after <= $0 }) {
            let pct = Int((after * 100).rounded())
            return .init(
                text: Lf("电量剩余 %@", new[.battery]?.value ?? "\(pct)%"),
                symbol: "battery.25",
                kind: .lowBattery(pct)
            )
        }
        if changed(was?.lowPower, power?.lowPower) {
            let enabled = power?.lowPower == true
            return .init(
                text: enabled ? L("已开启低电量模式") : L("已关闭低电量模式"),
                symbol: "leaf",
                kind: .lowPower(enabled)
            )
        }
        let audio = new[.volume]?.events
        if changed(old[.volume]?.events.outputName, audio?.outputName), let name = audio?.outputName {
            let isAirPods = name.localizedCaseInsensitiveContains("airpods")
            return .init(
                text: Lf("音频输出 · %@", name),
                symbol: isAirPods ? "airpodspro" : "headphones",
                kind: .audioOutput(isAirPods: isAirPods)
            )
        }
        if changed(old[.volume]?.events.muted, audio?.muted) {
            let muted = audio?.muted == true
            let level = new[.volume]?.level ?? 0
            return .init(
                text: muted ? L("已静音") : L("已取消静音"),
                symbol: "speaker.wave.2",
                kind: .volume(muted ? 0 : level, muted: muted)
            )
        }
        if let a = old[.disk]?.events.externalVolumes, let b = new[.disk]?.events.externalVolumes {
            if let added = b.subtracting(a).sorted().first {
                return .init(text: Lf("已挂载 %@", added), symbol: "externaldrive", kind: .disk(mounted: true))
            }
            if let removed = a.subtracting(b).sorted().first {
                return .init(text: Lf("已移除 %@", removed), symbol: "eject", kind: .disk(mounted: false))
            }
        }
        if changed(old[.network]?.events.connected, new[.network]?.events.connected) {
            let connected = new[.network]?.events.connected == true
            return .init(
                text: connected ? L("网络已恢复") : L("网络已断开"),
                symbol: "network",
                kind: .network(connected: connected)
            )
        }
        if let ssid = new[.wifi]?.events.networkName, old[.wifi]?.events.networkName != ssid {
            return .init(text: Lf("已加入 %@", ssid), symbol: "wifi", kind: .wifi)
        }
        if changed(old[.volume]?.level, new[.volume]?.level), let value = new[.volume]?.value {
            let level = new[.volume]?.level ?? 0
            let muted = new[.volume]?.events.muted == true || level <= 0.001
            return .init(
                text: Lf("音量 %@", value),
                symbol: "speaker.wave.2",
                kind: .volume(level, muted: muted)
            )
        }
        return nil
    }
}
