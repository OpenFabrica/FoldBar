import AppKit
import Combine
import IOKit.ps

extension Metric: Codable {}

enum Slot: String, CaseIterable, Identifiable {
    case ring = "外环", center = "中心", bar = "底条"
    var id: Self { self }
    var title: String { L(rawValue) }
    func accepts(_ metric: Metric) -> Bool {
        switch metric {
        case .display: return false
        case .bluetooth: return self == .center
        case .network: return self != .center
        case .cpu: return self != .bar
        default: return true
        }
    }
}

struct Assignment: Codable, Equatable {
    var ring: Metric
    var center: Metric
    var bar: Metric

    subscript(_ slot: Slot) -> Metric {
        get {
            switch slot { case .ring: return ring; case .center: return center; case .bar: return bar }
        }
        set {
            guard slot.accepts(newValue) else { return }
            switch slot { case .ring: ring = newValue; case .center: center = newValue; case .bar: bar = newValue }
        }
    }
    static var standard: Assignment {
        let sources = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let devices = IOPSCopyPowerSourcesList(sources).takeRetainedValue() as [CFTypeRef]
        let hasBattery = devices.contains { device in
            let info = IOPSGetPowerSourceDescription(sources, device)?.takeUnretainedValue() as? [String: Any]
            return info?[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }
        return Assignment(ring: hasBattery ? .battery : .memory, center: .bluetooth, bar: .network)
    }
}

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var symbol: String
    var assignment: Assignment

    var displayName: String { L(name) }

    static let availableSymbols: [String] = [
        "house.fill", "desktopcomputer", "moon.fill", "briefcase.fill",
        "airplane", "bolt.fill", "headphones", "gamecontroller.fill",
        "sparkles", "star.fill", "leaf.fill", "terminal.fill"
    ]

    static func starters(_ base: Assignment) -> [Profile] {
        [Profile(name: "日常", symbol: "house.fill", assignment: base),
         Profile(name: "工作", symbol: "desktopcomputer", assignment: .init(ring: .cpu, center: .memory, bar: .network)),
         Profile(name: "专注", symbol: "moon.fill", assignment: .init(ring: base.ring, center: .volume, bar: .memory))]
    }
}

enum HoverMode: String, Codable, CaseIterable {
    case none = "无动作", overview = "打开总览", expand = "展开图标"
    var title: String { L(rawValue) }
}
enum Palette: String, Codable, CaseIterable {
    case auto = "自动", mono = "单色", ocean = "Ocean", indigo = "Indigo", violet = "Violet", rose = "Rose", sunset = "Sunset", grass = "Grass", aurora = "Aurora"
    var title: String { L(rawValue) }
    var colors: [NSColor] {
        switch self {
        case .auto: return [.systemTeal, .systemGreen]
        case .mono: return [.labelColor, .labelColor]
        case .ocean: return [.systemCyan, .systemBlue]
        case .indigo: return [.systemBlue, .systemIndigo]
        case .violet: return [.systemIndigo, .systemPurple]
        case .rose: return [.systemPink, .systemPurple]
        case .sunset: return [.systemYellow, .systemOrange, .systemPink]
        case .grass: return [.systemGreen, .systemMint]
        case .aurora: return [.systemTeal, .systemBlue, .systemPurple]
        }
    }
}
enum RingStyle: String, Codable, CaseIterable {
    case solid = "实线", gradient = "渐变", segments = "分段"
    var title: String { L(rawValue) }
}
enum FillStyle: String, Codable, CaseIterable {
    case fade = "渐显", grow = "增长", snap = "逐格"
    var title: String { L(rawValue) }
}
enum Percentage: String, Codable, CaseIterable {
    case hidden = "隐藏", inside = "图标内", outside = "图标外"
    var title: String { L(rawValue) }
}
enum AnimationStyle: String, Codable, CaseIterable {
    case morph = "形变", fade = "淡入淡出"
    var title: String { L(rawValue) }
}
enum Theme: String, Codable, CaseIterable {
    case auto = "系统", light = "浅色", dark = "深色"
    var title: String { L(rawValue) }
}

struct Appearance: Codable, Equatable {
    var palette = Palette.auto
    var ring = RingStyle.solid
    var thickness = 2.0
    var track = true
    var segmentedBar = true
    var fill = FillStyle.fade
    var roundness = 1.0
    var ringPercent = false
    var scale = 1.0
    var batteryPercent = Percentage.hidden
}

struct FoldShortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt
}

struct MenuBarFoldOptions: Codable, Equatable {
    var autoCollapse = false
    var delay = 5.0
    var alwaysHidden = false
    var hideSeparators = false
    var fullMenuBar = false
    var expandOnHover = false
    var showSettingsOnLaunch = false
    var shortcut: FoldShortcut?
}

struct Configuration: Codable {
    static let rowOrder: [Metric] = [.battery, .wifi, .bluetooth, .volume, .display, .network, .memory, .cpu, .disk]
    var assignment: Assignment
    var profiles: [Profile]
    var rows = rowOrder
    var hidden: Set<Metric> = []
    var appearance = Appearance()
    var details = true
    var showProfiles = true
    var allowSwitching = true
    var moments = true
    var hover = HoverMode.expand
    var alwaysExpanded = false
    var foldMenuBar = false
    var menuBarFold = MenuBarFoldOptions()
    var hoverDelay = 0.15
    var closeDelay = 5.0
    var flip = false
    var animation = AnimationStyle.morph
    var duration = 0.5
    var rightClickOverview = false
    var theme = Theme.auto
    var language = AppLanguage.system
    init(base: Assignment) {
        assignment = base
        profiles = Profile.starters(base)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        assignment = try c.decode(Assignment.self, forKey: .assignment)
        profiles = try c.decode([Profile].self, forKey: .profiles)
        rows = try c.decodeIfPresent([Metric].self, forKey: .rows) ?? Self.rowOrder
        hidden = try c.decodeIfPresent(Set<Metric>.self, forKey: .hidden) ?? []
        appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? Appearance()
        details = try c.decodeIfPresent(Bool.self, forKey: .details) ?? true
        showProfiles = try c.decodeIfPresent(Bool.self, forKey: .showProfiles) ?? true
        allowSwitching = try c.decodeIfPresent(Bool.self, forKey: .allowSwitching) ?? true
        moments = try c.decodeIfPresent(Bool.self, forKey: .moments) ?? true
        hover = try c.decodeIfPresent(HoverMode.self, forKey: .hover) ?? .expand
        alwaysExpanded = try c.decodeIfPresent(Bool.self, forKey: .alwaysExpanded) ?? false
        foldMenuBar = try c.decodeIfPresent(Bool.self, forKey: .foldMenuBar) ?? false
        menuBarFold = try c.decodeIfPresent(MenuBarFoldOptions.self, forKey: .menuBarFold) ?? MenuBarFoldOptions()
        hoverDelay = try c.decodeIfPresent(Double.self, forKey: .hoverDelay) ?? 0.15
        closeDelay = try c.decodeIfPresent(Double.self, forKey: .closeDelay) ?? 5.0
        flip = try c.decodeIfPresent(Bool.self, forKey: .flip) ?? false
        animation = try c.decodeIfPresent(AnimationStyle.self, forKey: .animation) ?? .morph
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? 0.5
        rightClickOverview = try c.decodeIfPresent(Bool.self, forKey: .rightClickOverview) ?? false
        theme = try c.decodeIfPresent(Theme.self, forKey: .theme) ?? .auto
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
    }
}

final class BarState: ObservableObject {
    @Published var selected: Metric?
    @Published var readings: [Metric: Reading] = [:]
    @Published var previewMoment: Moment?
    @Published var foldShortcutUnavailable = false
    @Published var config: Configuration {
        didSet {
            L10n.language = config.language
            if let data = try? JSONEncoder().encode(config) { defaults.set(data, forKey: "configuration.v2") }
        }
    }
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: "configuration.v2"),
           let saved = try? JSONDecoder().decode(Configuration.self, from: data) {
            config = saved
        } else {
            var fresh = Configuration(base: .standard)
            if let legacy = defaults.stringArray(forKey: "slots") {
                var seen: Set<Metric> = []
                let valid = legacy.compactMap(Metric.init(rawValue:)).filter { seen.insert($0).inserted }
                if !valid.isEmpty {
                    fresh.rows = valid + fresh.rows.filter { !valid.contains($0) }
                    for (slot, metric) in zip(Slot.allCases, valid) { fresh.assignment[slot] = metric }
                }
            }
            fresh.alwaysExpanded = defaults.bool(forKey: "alwaysExpanded")
            config = fresh
        }
        L10n.language = config.language
    }
    var expandedSlots: [Metric] {
        let slots = Slot.allCases.map { config.assignment[$0] }
        return config.flip ? slots.reversed() : slots
    }
    func saveProfile(_ name: String, symbol: String = "star.fill") {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        config.profiles.append(.init(name: trimmed, symbol: symbol, assignment: config.assignment))
    }
    func updateProfile(_ id: UUID, name: String, symbol: String, assignment: Assignment? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = config.profiles.firstIndex(where: { $0.id == id }) else { return }
        config.profiles[index].name = trimmed
        config.profiles[index].symbol = symbol
        if let assignment { config.profiles[index].assignment = assignment }
    }
    func moveRow(_ metric: Metric, before target: Metric) {
        guard metric != target, let i = config.rows.firstIndex(of: metric),
              let j = config.rows.firstIndex(of: target) else { return }
        var rows = config.rows
        rows.insert(rows.remove(at: i), at: j)
        config.rows = rows
    }
}
