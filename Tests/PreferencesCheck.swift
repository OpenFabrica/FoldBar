import Foundation

@main
struct PreferencesCheck {
    static func main() {
        let name = "FoldBarTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(["unknown", "disk", "disk", "volume", "cpu"], forKey: "slots")
        let state = BarState(defaults: defaults)
        precondition(!state.config.foldMenuBar)
        precondition(state.config.rows.count == 9 && Set(state.config.rows).count == 9)
        precondition(state.config.assignment == Assignment(ring: .disk, center: .volume, bar: .network))
        state.config.assignment[.bar] = .display
        precondition(state.config.assignment.bar == .network)
        precondition(Set(Metric.allCases.filter(Slot.center.accepts)) == [.bluetooth, .cpu, .memory, .disk, .volume, .wifi, .battery])
        state.config.assignment[.ring] = .cpu
        state.config.hover = .overview
        state.config.foldMenuBar = true
        state.config.menuBarFold.autoCollapse = true
        state.config.menuBarFold.delay = 15
        state.config.menuBarFold.alwaysHidden = true
        state.config.menuBarFold.hideSeparators = true
        state.config.menuBarFold.fullMenuBar = true
        state.config.menuBarFold.expandOnHover = true
        state.config.menuBarFold.showSettingsOnLaunch = true
        state.config.menuBarFold.shortcut = FoldShortcut(keyCode: 80, modifiers: 0)
        state.config.hidden = [.volume]
        state.moveRow(.network, before: .disk)
        state.saveProfile(" 测试方案 ")
        let restored = BarState(defaults: defaults)
        precondition(restored.config.profiles.last?.name == "测试方案")
        precondition(restored.config.profiles.last?.assignment.ring == .cpu)
        precondition(restored.config.rows[0] == .network && restored.config.hidden == [.volume])
        precondition(restored.config.hover == .overview)
        precondition(restored.config.foldMenuBar)
        precondition(restored.config.menuBarFold == state.config.menuBarFold)

        let configKey = "configuration.v2"
        let savedConfig = defaults.data(forKey: configKey)!
        var oldConfig = (try! JSONSerialization.jsonObject(with: savedConfig)) as! [String: Any]
        oldConfig.removeValue(forKey: "foldMenuBar")
        oldConfig.removeValue(forKey: "menuBarFold")
        defaults.set(try! JSONSerialization.data(withJSONObject: oldConfig), forKey: configKey)
        let upgraded = BarState(defaults: defaults)
        precondition(!upgraded.config.foldMenuBar && upgraded.config.hover == .overview)
        precondition(upgraded.config.menuBarFold == MenuBarFoldOptions())
        precondition(upgraded.config.profiles.last?.name == "测试方案")

        let battery = Reading(value: "21%", detail: "", level: 0.21, events: MetricEvents(pluggedIn: false))
        var low = Reading(value: "20%", detail: "", level: 0.2, events: battery.events)
        precondition(Moments.change(from: [:], to: [.battery: battery]) == nil)
        precondition(Moments.change(from: [.battery: battery], to: [.battery: low])?.symbol == "battery.25")
        low.events.pluggedIn = true
        precondition(Moments.change(from: [.battery: battery], to: [.battery: low])?.symbol == "powerplug")
        precondition(Moments.change(from: [.battery: low], to: [.battery: low]) == nil)

        state.config.language = .en
        precondition(Metric.battery.title == "Battery" && Slot.ring.title == "Ring" && HoverMode.expand.title == "Expand into Icons")
        state.config.language = .zhHant
        precondition(Metric.memory.title == "記憶體" && Slot.ring.title == "外環")
        state.config.language = .ja
        precondition(Metric.battery.title == "バッテリー" && Slot.center.title == "センター")
        state.config.language = .zhHans
        precondition(Metric.battery.title == "电池" && Slot.bar.title == "底条")
        let restoredLang = BarState(defaults: defaults)
        precondition(restoredLang.config.language == .zhHans)
        print("三槽约束、旧设置迁移、方案恢复、行序、事件提示与多语言切换通过")
    }
}
