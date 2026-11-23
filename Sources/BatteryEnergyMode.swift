import Foundation

enum BatteryEnergyMode: Int, CaseIterable {
    case low = 1, automatic = 0, high = 2

    var title: String {
        switch self {
        case .low: return L("低能耗")
        case .automatic: return L("自动")
        case .high: return L("高能耗")
        }
    }
}

enum BatteryPowerSource: String, CaseIterable {
    case battery = "Battery Power:"
    case adapter = "AC Power:"

    var title: String { self == .battery ? L("使用电池") : L("使用电源适配器") }
    var pmsetFlag: String { self == .battery ? "-b" : "-c" }
}

enum BatteryEnergySettings {
    enum Key: String {
        case powerMode = "powermode"
        case lowPowerMode = "lowpowermode"
    }

    struct Profile: Equatable, Identifiable {
        let source: BatteryPowerSource
        let mode: BatteryEnergyMode
        let available: [BatteryEnergyMode]
        let key: Key
        var id: BatteryPowerSource { source }
    }

    static func read() -> [Profile]? {
        guard let settings = run("/usr/bin/pmset", ["-g", "custom"]),
              let capabilities = run("/usr/bin/pmset", ["-g", "cap"]) else { return nil }
        return profiles(from: settings, capabilities: capabilities)
    }

    /// 只读取明确属于电池或电源适配器的设置。较旧的 macOS 使用 lowpowermode 开关。
    static func profiles(from settings: String, capabilities: String) -> [Profile] {
        let features = Set(capabilities.split(whereSeparator: \.isWhitespace))
        var values: [BatteryPowerSource: [Key: Int]] = [:]
        var source: BatteryPowerSource?
        for line in settings.split(whereSeparator: \.isNewline) {
            let row = line.trimmingCharacters(in: .whitespaces)
            if row.hasSuffix(":") {
                source = BatteryPowerSource(rawValue: row)
                continue
            }
            let fields = row.split(whereSeparator: \.isWhitespace)
            if let source, fields.count == 2, let key = Key(rawValue: String(fields[0])), let value = Int(fields[1]) {
                values[source, default: [:]][key] = value
            }
        }
        return BatteryPowerSource.allCases.compactMap { source in
            guard let settings = values[source] else { return nil }
            if let value = settings[.powerMode] {
                guard let mode = BatteryEnergyMode(rawValue: value) else { return nil }
                let available = BatteryEnergyMode.allCases.filter { option in
                    switch option {
                    case .automatic: return true
                    case .low: return mode == .low || features.contains("lowpowermode")
                    case .high: return mode == .high || features.contains("highpowermode")
                    }
                }
                guard available.count > 1 else { return nil }
                return Profile(source: source, mode: mode, available: available, key: .powerMode)
            }
            guard let value = settings[.lowPowerMode], value == 0 || value == 1 else { return nil }
            return Profile(source: source, mode: value == 1 ? .low : .automatic,
                           available: [.low, .automatic], key: .lowPowerMode)
        }
    }

    /// 只写入所选供电方式。返回系统读回的配置、取消时的原配置，或读写失败时的 nil。
    static func set(_ mode: BatteryEnergyMode, for source: BatteryPowerSource) -> [Profile]? {
        guard let before = read(), let profile = before.first(where: { $0.source == source }),
              profile.available.contains(mode) else { return nil }
        guard profile.mode != mode else { return before }
        let script = """
        try
            do shell script "/usr/bin/pmset \(source.pmsetFlag) \(profile.key.rawValue) \(mode.rawValue)" with administrator privileges
            return "applied"
        on error number -128
            return "cancelled"
        end try
        """
        guard let result = run("/usr/bin/osascript", ["-e", script]) else { return nil }
        if result == "cancelled\n" { return read() }
        guard let after = read(), after.contains(where: { $0.source == source && $0.mode == mode }) else { return nil }
        return after
    }

    private static func run(_ path: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if path == "/usr/bin/pmset" { process.environment = ["LC_ALL": "C"] }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
