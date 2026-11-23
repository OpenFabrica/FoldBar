import AppKit
import CoreLocation
import CoreWLAN
import SwiftUI

private struct NearbyNetwork: Identifiable {
    let network: CWNetwork
    let name: String
    let security: CWSecurity
    let known: Bool
    var id: String { "\(security.rawValue):\(name)" }
    var needsPassword: Bool { ![.none, .OWE, .oweTransition].contains(security) }
    var enterprise: Bool { [.dynamicWEP, .wpaEnterprise, .wpaEnterpriseMixed, .wpa2Enterprise, .wpa3Enterprise, .enterprise].contains(security) }

    static let modes: [(CWSecurity, String)] = [
        (.wpa3Enterprise, "WPA3 Enterprise"), (.wpa2Enterprise, "WPA2 Enterprise"),
        (.wpaEnterpriseMixed, "WPA/WPA2 Enterprise"), (.wpaEnterprise, "WPA Enterprise"),
        (.dynamicWEP, "动态 WEP"), (.enterprise, "企业网络"),
        (.wpa3Transition, "WPA2/WPA3"), (.wpa3Personal, "WPA3"), (.wpa2Personal, "WPA2"),
        (.wpaPersonalMixed, "WPA/WPA2"), (.wpaPersonal, "WPA"), (.personal, "个人网络"),
        (.WEP, "WEP"), (.oweTransition, "OWE 过渡"), (.OWE, "OWE"), (.none, "开放")
    ]
    var securityName: String { L(Self.modes.first { $0.0 == security }?.1 ?? "未知认证") }
}

private struct WiFiLink: Equatable {
    let name: String
    let security: CWSecurity
    let bssid: String?

    static func read(_ interface: CWInterface?) -> Self? {
        guard let interface, let ssid = interface.ssid() else { return nil }
        return Self(name: ssid, security: interface.security(), bssid: interface.bssid()?.lowercased())
    }

    func rowID(in rows: [NearbyNetwork]) -> String? {
        let candidates = rows.filter { $0.name == name }
        if let bssid, let row = candidates.first(where: { $0.network.bssid?.lowercased() == bssid }) {
            return row.id
        }
        if let row = candidates.first(where: { $0.security == security }) { return row.id }
        guard security != .unknown else { return nil }
        return candidates.first { $0.network.supportsSecurity(security) }?.id
    }

    func disconnectIfCurrent(_ actual: WiFiLink?, action: () -> Void) throws {
        guard self == actual else { throw ConnectionChanged() }
        action()
    }

    private struct ConnectionChanged: LocalizedError {
        var errorDescription: String? { L("当前 Wi-Fi 已变化，已取消断开操作。") }
    }
}

private final class WiFiNetworks: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var authorization: CLAuthorizationStatus
    @Published private(set) var status: WiFiStatus?
    @Published private(set) var current: WiFiLink?
    @Published private(set) var networks: [NearbyNetwork] = []
    @Published private(set) var savedNames: [String] = []
    @Published private(set) var busy = false
    @Published private(set) var hasScanned = false
    @Published private(set) var message: String?
    private let location = CLLocationManager()
    private let queue = DispatchQueue(label: "foldbar.wifi", qos: .userInitiated)
    private var visible = false
    private var checkingLink = false

    var authorized: Bool { authorization == .authorizedAlways }

    override init() {
        authorization = location.authorizationStatus
        super.init()
        location.delegate = self
    }

    func appear() {
        visible = true
        refresh()
    }

    func disappear() { visible = false }

    func requestAccess() {
        if authorization == .notDetermined {
            NSApp.activate()
            location.requestWhenInUseAuthorization()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard authorization != manager.authorizationStatus else { return }
        authorization = manager.authorizationStatus
        networks = []
        savedNames = []
        current = nil
        hasScanned = false
        if visible { refresh() }
    }

    func refresh() { perform { _ in } }
    func setPower(_ power: Bool) { perform { try $0.setPower(power) } }
    func disconnect(_ expected: WiFiLink) {
        perform { interface in
            try expected.disconnectIfCurrent(WiFiLink.read(interface)) { interface.disassociate() }
        }
    }

    // 状态检查只读取当前链路。附近网络的扫描独立进行。
    func checkLink() {
        guard visible, !busy, !checkingLink else { return }
        checkingLink = true
        let canReadNames = authorized
        queue.async {
            let interface = CWWiFiClient.shared().interface()
            let status = interface.map(WiFiStatus.init)
            let link = canReadNames && status?.connected == true ? WiFiLink.read(interface) : nil
            DispatchQueue.main.async {
                self.checkingLink = false
                guard self.visible, !self.busy, self.authorized == canReadNames else { return }
                let enabled = status?.powered == true && self.status?.powered != true
                if self.status != status { self.status = status }
                if self.current != link { self.current = link }
                if enabled { self.refresh() }
                if status?.powered != true {
                    self.networks = []
                    self.savedNames = []
                    self.hasScanned = false
                }
            }
        }
    }

    func join(_ row: NearbyNetwork, user: String, password: String) {
        perform { interface in
            if row.enterprise {
                try interface.associate(toEnterpriseNetwork: row.network, identity: nil, username: user, password: password)
            } else {
                try interface.associate(to: row.network, password: password.isEmpty ? nil : password)
            }
        }
    }

    private func perform(_ action: @escaping (CWInterface) throws -> Void) {
        guard !busy else { return }
        busy = true
        message = nil
        let canReadNames = authorized
        queue.async {
            let interface = CWWiFiClient.shared().interface()
            var problem: String?
            var rows: [NearbyNetwork] = []
            var saved: [String] = []
            if let interface {
                do { try action(interface) }
                catch { problem = error.localizedDescription }
                if canReadNames && interface.powerOn() {
                    let profiles = interface.configuration()?.networkProfiles.array as? [CWNetworkProfile] ?? []
                    saved = Array(Set(profiles.compactMap(\.ssid))).sorted()
                    do {
                        let scan = try interface.scanForNetworks(withSSID: nil)
                        var byIdentity: [String: NearbyNetwork] = [:]
                        for network in scan.sorted(by: { $0.rssiValue > $1.rssiValue }) {
                            guard let name = network.ssid, !name.isEmpty else { continue }
                            let security = NearbyNetwork.modes.first { network.supportsSecurity($0.0) }?.0 ?? .unknown
                            let known = profiles.contains { $0.ssid == name && network.supportsSecurity($0.security) }
                            let row = NearbyNetwork(network: network, name: name, security: security, known: known)
                            if byIdentity[row.id] == nil { byIdentity[row.id] = row }
                        }
                        rows = byIdentity.values.sorted { $0.network.rssiValue > $1.network.rssiValue }
                    } catch { if problem == nil { problem = error.localizedDescription } }
                }
            }
            let status = interface.map(WiFiStatus.init)
            let link = canReadNames && status?.connected == true ? WiFiLink.read(interface) : nil
            let result = (rows, saved, problem)
            DispatchQueue.main.async {
                self.status = status
                self.busy = false
                guard self.authorized == canReadNames else {
                    if self.visible { self.refresh() }
                    return
                }
                self.current = link
                self.networks = result.0
                self.savedNames = result.1
                self.message = result.2
                self.hasScanned = canReadNames && status?.powered == true && result.2 == nil
            }
        }
    }
}

struct WiFiPanel: View {
    @Binding var allowSwitching: Bool
    @StateObject private var model = WiFiNetworks()
    @State private var joining: String?
    @State private var password = ""
    @State private var username = ""

    @State private var hoveredID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let status = model.status {
                let power = status.powered
                HStack(spacing: 10) {
                    Circle()
                        .fill(power ? Color.accentColor : Color.primary.opacity(0.1))
                        .frame(width: 28, height: 28)
                        .overlay {
                            Image(systemName: power ? "wifi" : "wifi.slash")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(power ? .white : .primary)
                        }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(power ? (model.current?.name ?? L("Wi-Fi 已开启")) : L("Wi-Fi 已关闭"))
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        if power || allowSwitching {
                            Text(connectionSubtitle(for: status))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if model.busy { ProgressView().controlSize(.small) }
                    Button(action: model.refresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.07), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("刷新无线网络"))
                    .help(L("刷新无线网络"))
                    if allowSwitching {
                        Toggle("Wi-Fi", isOn: Binding(get: { power }, set: model.setPower))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))

                if !allowSwitching {
                    Button(L("启用 Wi-Fi 与蓝牙切换")) { allowSwitching = true }
                        .controlSize(.small)
                }

                if power {
                    if !model.authorized {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("macOS 需要位置权限才能显示 Wi-Fi 名称及附近网络。"))
                                .font(.caption).foregroundStyle(.secondary)
                            Button(model.authorization == .notDetermined ? L("允许位置访问") : L("位置隐私设置"), action: model.requestAccess)
                                .controlSize(.small)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                    } else {
                        if let current = model.current, allowSwitching {
                            Button(L("断开当前网络")) { model.disconnect(current) }
                                .controlSize(.small)
                        }
                        group(L("已知网络"), rows: model.networks.filter(\.known))
                        group(L("附近网络"), rows: model.networks.filter { !$0.known })
                        let unavailable = model.savedNames.filter { name in !model.networks.contains { $0.name == name } }
                        if !unavailable.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("不在范围内"))
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(unavailable, id: \.self) {
                                        Text($0).font(.system(size: 12.5)).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
                            }
                        }
                        if model.hasScanned && model.networks.isEmpty {
                            Text(L("没有发现可见网络。")).font(.callout).foregroundStyle(.secondary).padding(.horizontal, 4)
                        }
                    }
                }
            } else if !model.busy {
                Text(L("未找到 Wi-Fi 接口。")).font(.callout).foregroundStyle(.secondary).padding(10)
            }
            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
        }
        .disabled(model.busy)
        .onAppear(perform: model.appear)
        .onChange(of: allowSwitching) { _, enabled in
            if !enabled { clearCredentials() }
        }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                model.checkLink()
            }
        }
        .onDisappear {
            model.disappear()
            clearCredentials()
        }
    }

    private func connectionSubtitle(for status: WiFiStatus) -> String {
        guard status.powered else { return L("点击右侧开关开启") }
        guard let connected = status.connected else { return L("连接状态未知") }
        return connected ? L("已连接") : L("未连接网络")
    }

    @ViewBuilder private func group(_ title: String, rows: [NearbyNetwork]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                let selectedID = model.current?.rowID(in: model.networks)
                VStack(spacing: 2) {
                    ForEach(rows) { row in
                        let isCurrent = selectedID == row.id
                        let canJoin = allowSwitching && !isCurrent && row.security != .unknown
                        VStack(alignment: .leading, spacing: 6) {
                            if canJoin {
                                Button {
                                    clearCredentials()
                                    if row.needsPassword { joining = row.id }
                                    else { model.join(row, user: "", password: "") }
                                } label: {
                                    rowLabel(row, isCurrent: false, canJoin: true)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .background {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(hoveredID == row.id && !model.busy ? Color.primary.opacity(0.07) : .clear)
                                }
                                .onHover { inside in
                                    if inside { hoveredID = row.id }
                                    else if hoveredID == row.id { hoveredID = nil }
                                }
                            } else {
                                rowLabel(row, isCurrent: isCurrent, canJoin: false)
                            }
                            if canJoin && joining == row.id {
                                VStack(alignment: .leading, spacing: 6) {
                                    if row.enterprise { TextField(L("账户"), text: $username).textFieldStyle(.roundedBorder) }
                                    SecureField(L("网络密码"), text: $password).textFieldStyle(.roundedBorder)
                                    HStack {
                                        Button(L("连接")) {
                                            model.join(row, user: username, password: password)
                                            clearCredentials()
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                        .disabled(password.isEmpty || (row.enterprise && username.isEmpty))
                                        Button(L("取消"), action: clearCredentials).controlSize(.small)
                                    }
                                }
                                .padding(.leading, 41)
                                .padding(.trailing, 8)
                                .padding(.bottom, 6)
                            }
                        }
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            }
        }
    }

    private func rowLabel(_ row: NearbyNetwork, isCurrent: Bool, canJoin: Bool) -> some View {
        HStack(spacing: 9) {
            Circle()
                .fill(isCurrent ? Color.accentColor : Color.primary.opacity(0.09))
                .frame(width: 24, height: 24)
                .overlay {
                    Image(systemName: "wifi")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isCurrent ? .white : .primary)
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name)
                    .font(.system(size: 12.5, weight: isCurrent ? .semibold : .regular))
                    .lineLimit(1)
                Text("\(row.securityName) · \(row.network.rssiValue) dBm")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            if isCurrent {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel(L("当前网络"))
            } else if canJoin {
                Text(L("加入"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func clearCredentials() {
        joining = nil
        username = ""
        password = ""
    }
}
