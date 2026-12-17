import Darwin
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

    enum Change: Equatable {
        case applied([Profile])
        case needsSetup
        case failed
    }

    /// 普通选择只尝试非交互写入。返回系统读回的值，或说明是否需要用户启用权限。
    static func set(_ mode: BatteryEnergyMode, for source: BatteryPowerSource,
                    readProfiles: () -> [Profile]? = read,
                    write: ([String]) -> ChangeStatus = writeMode) -> Change {
        guard let before = readProfiles(), let profile = before.first(where: { $0.source == source }),
              profile.available.contains(mode) else { return .failed }
        guard profile.mode != mode else { return .applied(before) }
        switch write([source.pmsetFlag, profile.key.rawValue, String(mode.rawValue)]) {
        case .needsSetup: return .needsSetup
        case .failed: return .failed
        case .success:
            guard let after = readProfiles(), after.contains(where: { $0.source == source && $0.mode == mode })
            else { return .failed }
            return .applied(after)
        }
    }

    enum ChangeStatus { case success, needsSetup, failed }

    private static func writeMode(_ arguments: [String]) -> ChangeStatus {
        guard let result = execute("/usr/bin/sudo", ["-n", "--", "/usr/bin/pmset"] + arguments) else { return .failed }
        if result.status == 0 { return .success }
        return result.output.contains("sudo: a password is required") ? .needsSetup : .failed
    }

    /// 每一行只允许一个完整参数组合。数值 UID 将规则绑定到发起设置的本机用户。
    static func sudoPolicy(for profiles: [Profile], uid: uid_t) -> String {
        profiles.flatMap { profile in
            profile.available.map { mode in
                "#\(uid) ALL=(root) NOPASSWD: /usr/bin/pmset \(profile.source.pmsetFlag) \(profile.key.rawValue) \(mode.rawValue)"
            }
        }.joined(separator: "\n") + "\n"
    }

    enum Setup { case enabled, cancelled, failed }

    /// 仅在用户点击启用时安装规则。临时文件放在 root 管理的目录，验过语法再原子替换。
    static func enablePasswordlessSwitching() -> Setup {
        let uid = getuid()
        guard uid != 0, let profiles = read(), !profiles.isEmpty else { return .failed }
        let policy = sudoPolicy(for: profiles, uid: uid)
        let installation = """
        set -eu
        cd /private/etc/sudoers.d
        tmp=$(/usr/bin/mktemp .foldbar-energy.XXXXXXXX)
        trap '/bin/rm -f "$tmp"' EXIT
        /bin/cat > "$tmp" <<'FOLDBAR_RULES'
        \(policy)FOLDBAR_RULES
        /usr/sbin/chown root:wheel "$tmp"
        /bin/chmod 0440 "$tmp"
        /usr/sbin/visudo -cf "$tmp" >/dev/null
        /bin/mv -f "$tmp" foldbar-energy-\(uid)
        """
        let script = """
        on run argv
            try
                do shell script (item 1 of argv) with administrator privileges
                return "enabled"
            on error number -128
                return "cancelled"
            end try
        end run
        """
        switch run("/usr/bin/osascript", ["-e", script, installation]) {
        case "enabled\n": return .enabled
        case "cancelled\n": return .cancelled
        default: return .failed
        }
    }

    private static func run(_ path: String, _ arguments: [String]) -> String? {
        guard let result = execute(path, arguments), result.status == 0 else { return nil }
        return result.output
    }

    private static func execute(_ path: String, _ arguments: [String]) -> (status: Int32, output: String)? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
