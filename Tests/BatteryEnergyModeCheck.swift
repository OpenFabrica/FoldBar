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
        print("能耗模式检查通过：三档、旧版两档、独立供电配置及未知状态")
    }
}
