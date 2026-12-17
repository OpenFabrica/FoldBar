@main
struct BatteryEnergyModeCheck {
    static func main() {
        let modern = """
        Battery Power:
         powermode 1
        UPS Power:
         powermode 2
        AC Power:
         powermode 0
        """
        let full = BatteryEnergySettings.profiles(from: modern, capabilities: "lowpowermode\nhighpowermode")
        precondition(full.map(\.source) == [.battery, .adapter])
        precondition(full.map(\.mode) == [.low, .automatic])
        precondition(full.allSatisfy { $0.key == .powerMode && $0.available == [.low, .automatic, .high] })
        precondition(full.map { $0.source.pmsetFlag } == ["-b", "-c"])

        let limited = BatteryEnergySettings.profiles(from: modern, capabilities: "lowpowermode")
        precondition(limited.allSatisfy { $0.available == [.low, .automatic] })

        let legacy = """
        Battery Power:
         lowpowermode 0
        AC Power:
         lowpowermode 1
        """
        let legacyProfiles = BatteryEnergySettings.profiles(from: legacy, capabilities: "lowpowermode")
        precondition(legacyProfiles.map(\.mode) == [.automatic, .low])
        precondition(legacyProfiles.allSatisfy { $0.key == .lowPowerMode && $0.available == [.low, .automatic] })

        let unknown = BatteryEnergySettings.profiles(from: "AC Power:\n powermode 99\n lowpowermode 0", capabilities: "lowpowermode")
        precondition(unknown.isEmpty)
        let unsupported = BatteryEnergySettings.profiles(from: "AC Power:\n powermode 0", capabilities: "standby")
        precondition(unsupported.isEmpty)
        let expectedPolicy = """
        #501 ALL=(root) NOPASSWD: /usr/bin/pmset -b powermode 1
        #501 ALL=(root) NOPASSWD: /usr/bin/pmset -b powermode 0
        #501 ALL=(root) NOPASSWD: /usr/bin/pmset -b powermode 2
        #501 ALL=(root) NOPASSWD: /usr/bin/pmset -c powermode 1
        #501 ALL=(root) NOPASSWD: /usr/bin/pmset -c powermode 0
        #501 ALL=(root) NOPASSWD: /usr/bin/pmset -c powermode 2

        """
        precondition(BatteryEnergySettings.sudoPolicy(for: full, uid: 501) == expectedPolicy)
        let legacyPolicy = BatteryEnergySettings.sudoPolicy(for: legacyProfiles, uid: 502)
        precondition(legacyPolicy.split(separator: "\n").count == 4)
        precondition(legacyPolicy.contains("#502 ALL=(root) NOPASSWD: /usr/bin/pmset -c lowpowermode 1"))
        precondition(!legacyPolicy.contains("lowpowermode 2"))

        let noWrite: ([String]) -> BatteryEnergySettings.ChangeStatus = { _ in
            preconditionFailure("相同或不支持的模式不应触发写入")
        }
        precondition(BatteryEnergySettings.set(.low, for: .battery, readProfiles: { full }, write: noWrite) == .applied(full))
        precondition(BatteryEnergySettings.set(.high, for: .adapter, readProfiles: { limited }, write: noWrite) == .failed)
        for status in [BatteryEnergySettings.ChangeStatus.needsSetup, .failed, .success] {
            let result = BatteryEnergySettings.set(.high, for: .adapter, readProfiles: { full }) { arguments in
                precondition(arguments == ["-c", "powermode", "2"])
                return status
            }
            // 即使命令返回成功，也需要读回新值。
            precondition(result == (status == .needsSetup ? .needsSetup : .failed))
        }
        var snapshots = [full, BatteryEnergySettings.profiles(
            from: modern.replacingOccurrences(of: "AC Power:\n powermode 0", with: "AC Power:\n powermode 2"),
            capabilities: "lowpowermode\nhighpowermode")]
        let after = snapshots[1]
        precondition(after.map(\.mode) == [.low, .high])
        precondition(BatteryEnergySettings.set(.high, for: .adapter, readProfiles: { snapshots.removeFirst() },
                                               write: { _ in .success }) == .applied(after))
        print("能耗模式检查通过：能力解析、规则范围、免密写入、权限缺失及系统读回")
    }
}
