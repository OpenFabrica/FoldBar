import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import SwiftUI

private struct ScreenEntry: Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let mirroredFrom: CGDirectDisplayID
    let current: CGDisplayMode?
    let colorSpace: String?
    let headroom: CGFloat?
    let modes: [CGDisplayMode]

    static func label(_ mode: CGDisplayMode) -> String {
        let rate = mode.refreshRate > 0 ? mode.refreshRate.formatted(.number.precision(.fractionLength(0...2))) + " Hz" : L("自动")
        let scale = mode.pixelWidth > mode.width ? " · HiDPI" : ""
        return "\(mode.width) × \(mode.height) · \(rate)\(scale)"
    }
}

@MainActor
private final class ScreenControls: ObservableObject {
    static let shared = ScreenControls()
    @Published var screens: [ScreenEntry] = []
    @Published var selected: CGDirectDisplayID = CGMainDisplayID()
    @Published var message: String?
    @Published var remaining: Int?
    @Published var awake = false
    @Published var awakeUntil: Date?
    private var assertion: IOPMAssertionID = 0
    private var overlays: [NSWindow] = []
    private var overlayTask: Task<Void, Never>?
    private var countdown: Task<Void, Never>?
    private var pending: (id: CGDirectDisplayID, original: CGDisplayMode, preview: CGDisplayMode)?
    private let displayNumber = NSDeviceDescriptionKey("NSScreenNumber")

    func refresh() {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { message = L("无法读取显示器列表"); return }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { message = L("无法读取显示器列表"); return }
        screens = ids.prefix(Int(count)).enumerated().map { index, id in
            let screen = NSScreen.screens.first { ($0.deviceDescription[displayNumber] as? NSNumber)?.uint32Value == id }
            let current = CGDisplayCopyDisplayMode(id)
            let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
            var modes = (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? [])
                .filter { $0.isUsableForDesktopGUI() }
            if let current { modes.insert(current, at: 0) }
            var seen = Set<String>()
            modes = modes.filter { seen.insert(ScreenEntry.label($0)).inserted }.sorted {
                if $0.width != $1.width { return $0.width < $1.width }
                if $0.height != $1.height { return $0.height < $1.height }
                return $0.refreshRate < $1.refreshRate
            }
            return ScreenEntry(id: id, name: screen?.localizedName ?? Lf("显示器 %d", index + 1),
                               mirroredFrom: CGDisplayMirrorsDisplay(id), current: current,
                               colorSpace: screen?.colorSpace?.localizedName,
                               headroom: screen?.maximumPotentialExtendedDynamicRangeColorComponentValue,
                               modes: modes)
        }
        if !screens.contains(where: { $0.id == selected }) { selected = screens.first?.id ?? 0 }
        if let pending, !screens.contains(where: { $0.id == pending.id }) {
            finishPreview()
            message = L("显示器已断开，预览已结束")
        }
        if let awakeUntil, awakeUntil <= Date() {
            awake = false
            self.awakeUntil = nil
            assertion = 0
        }
    }

    private func apply(_ body: (CGDisplayConfigRef) -> CGError, lifespan: CGConfigureOption = .forSession) -> CGError {
        var config: CGDisplayConfigRef?
        let started = CGBeginDisplayConfiguration(&config)
        guard started == .success, let config else { return started == .success ? .failure : started }
        let result = body(config)
        guard result == .success else {
            CGCancelDisplayConfiguration(config)
            return result
        }
        return CGCompleteDisplayConfiguration(config, lifespan)
    }

    private func report(_ result: CGError) {
        message = result == .success ? nil : Lf("系统未能完成显示设置（%d）", Int(result.rawValue))
        refresh()
    }

    func makeMain(_ id: CGDirectDisplayID) {
        guard pending == nil, CGDisplayIsOnline(id) != 0 else { return }
        let target = CGDisplayBounds(id).origin
        report(apply { config in
            for screen in screens where screen.mirroredFrom == 0 {
                let origin = CGDisplayBounds(screen.id).origin
                let status = CGConfigureDisplayOrigin(config, screen.id, Int32(origin.x - target.x), Int32(origin.y - target.y))
                if status != .success { return status }
            }
            return .success
        })
    }

    func mirror(_ id: CGDirectDisplayID, from source: CGDirectDisplayID) {
        guard pending == nil, CGDisplayIsOnline(id) != 0,
              source == 0 || CGDisplayIsOnline(source) != 0 else { return }
        report(apply { CGConfigureDisplayMirrorOfDisplay($0, id, source) })
    }

    func preview(_ screen: CGDirectDisplayID, mode: CGDisplayMode) {
        guard pending == nil, CGDisplayIsOnline(screen) != 0,
              let original = CGDisplayCopyDisplayMode(screen),
              original.ioDisplayModeID != mode.ioDisplayModeID else { return }
        // An application-scoped preview also rolls back when the process terminates.
        let result = apply({ CGConfigureDisplayWithDisplayMode($0, screen, mode, nil) }, lifespan: .forAppOnly)
        guard result == .success else { report(result); return }
        pending = (screen, original, mode)
        remaining = 15
        report(result)
        let deadline = Date().addingTimeInterval(15)
        countdown = Task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                let seconds = Int(ceil(deadline.timeIntervalSinceNow))
                if seconds <= 0 { resolvePreview(keep: false); return }
                remaining = seconds
            }
        }
    }

    func resolvePreview(keep: Bool) {
        guard let change = pending else { return }
        guard let current = CGDisplayCopyDisplayMode(change.id),
              current.ioDisplayModeID == change.preview.ioDisplayModeID else {
            finishPreview()
            message = L("显示配置已在其他位置变更，预览已结束")
            refresh()
            return
        }
        let result = apply { CGConfigureDisplayWithDisplayMode($0, change.id, keep ? change.preview : change.original, nil) }
        if result == .success {
            finishPreview()
        } else if !keep {
            countdown?.cancel()
            remaining = 0
        }
        report(result)
    }

    private func finishPreview() {
        countdown?.cancel()
        countdown = nil
        pending = nil
        remaining = nil
    }

    func identify(_ id: CGDirectDisplayID) {
        guard let screen = NSScreen.screens.first(where: { ($0.deviceDescription[displayNumber] as? NSNumber)?.uint32Value == id })
        else { message = L("镜像屏共用同一画面，无法单独标记"); return }
        overlayTask?.cancel()
        overlays.forEach { $0.orderOut(nil) }
        let rect = NSRect(x: screen.frame.midX - 150, y: screen.frame.midY - 38, width: 300, height: 76)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: Text(screen.localizedName).font(.title2.bold())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)))
        panel.orderFrontRegardless()
        overlays = [panel]
        overlayTask = Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            panel.orderOut(nil)
            overlays = []
        }
    }

    func startAwake(minutes: Int) {
        guard !awake else { return }
        let timeout = Double(minutes * 60)
        var newID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithDescription(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            "FoldBar Keep Awake" as CFString, nil, nil, nil, timeout, kIOPMAssertionTimeoutActionRelease as CFString, &newID)
        guard result == kIOReturnSuccess else { message = Lf("无法阻止显示器休眠（%d）", Int(result)); return }
        assertion = newID
        awakeUntil = minutes > 0 ? Date().addingTimeInterval(timeout) : nil
        awake = true
        message = nil
    }

    func stopAwake() {
        guard awake else { return }
        let result = IOPMAssertionRelease(assertion)
        guard result == kIOReturnSuccess else { refresh(); message = Lf("无法结束防休眠（%d）", Int(result)); return }
        awake = false
        awakeUntil = nil
        assertion = 0
        message = nil
    }
}

struct DisplayPanel: View {
    @ObservedObject private var controls = ScreenControls.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if controls.screens.count > 1 {
                HStack(spacing: 6) {
                    ForEach(controls.screens) { screen in
                        let selected = screen.id == controls.selected
                        Button {
                            controls.selected = screen.id
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: CGDisplayIsBuiltin(screen.id) != 0 ? "laptopcomputer" : "display")
                                    .font(.system(size: 13, weight: .medium))
                                Text(screen.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let screen = controls.screens.first(where: { $0.id == controls.selected }) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 9) {
                        Circle()
                            .fill(Color.primary.opacity(0.1))
                            .frame(width: 28, height: 28)
                            .overlay {
                                Image(systemName: CGDisplayIsBuiltin(screen.id) != 0 ? "laptopcomputer" : "display")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(screen.name)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                            Text(screen.id == CGMainDisplayID() ? Lf("主显示器 · %@", CGDisplayIsBuiltin(screen.id) != 0 ? L("内置") : L("外接")) : (CGDisplayIsBuiltin(screen.id) != 0 ? L("内置显示器") : L("外接显示器")))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(L("识别")) { controls.identify(screen.id) }
                            .controlSize(.small)
                    }

                    if screen.id != CGMainDisplayID() && screen.mirroredFrom == 0 {
                        Button(L("设为主显示器")) { controls.makeMain(screen.id) }
                            .controlSize(.small)
                            .disabled(controls.remaining != nil)
                    }

                    if controls.screens.count > 1 {
                        Picker(L("镜像来源"), selection: Binding(get: { screen.mirroredFrom }, set: { controls.mirror(screen.id, from: $0) })) {
                            Text(L("独立显示")).tag(CGDirectDisplayID(0))
                            ForEach(controls.screens.filter { $0.id != screen.id && $0.mirroredFrom == 0 }) { Text($0.name).tag($0.id) }
                        }
                        .controlSize(.small)
                        .disabled(controls.remaining != nil)
                    }

                    Divider().opacity(0.55)

                    VStack(spacing: 6) {
                        if let current = screen.current {
                            infoRow(L("渲染像素"), "\(current.pixelWidth) × \(current.pixelHeight)")
                        }
                        if let color = screen.colorSpace {
                            infoRow(L("色彩配置"), color)
                        }
                        if let headroom = screen.headroom {
                            infoRow(L("动态范围"), headroom > 1 ? String(format: "HDR · %.1f×", headroom) : L("标准"))
                        }
                    }

                    if let current = screen.current {
                        Divider().opacity(0.55)
                        Picker(L("显示模式"), selection: Binding(get: { current.ioDisplayModeID }, set: { selected in
                            if let mode = screen.modes.first(where: { $0.ioDisplayModeID == selected }) {
                                controls.preview(screen.id, mode: mode)
                            }
                        })) {
                            ForEach(screen.modes, id: \.ioDisplayModeID) { Text(ScreenEntry.label($0)).tag($0.ioDisplayModeID) }
                        }
                        .controlSize(.small)
                        .disabled(controls.remaining != nil || screen.mirroredFrom != 0)
                    }
                }
                .padding(11)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            }

            if let remaining = controls.remaining {
                VStack(alignment: .leading, spacing: 8) {
                    Text(remaining > 0 ? Lf("%d 秒后恢复原显示模式", remaining) : L("恢复显示模式失败，可再次尝试"))
                        .font(.callout.weight(.medium))
                    HStack {
                        Button(L("恢复")) { controls.resolvePreview(keep: false) }.controlSize(.small)
                        Button(L("保留")) { controls.resolvePreview(keep: true) }.buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.14)))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 9) {
                    Circle()
                        .fill(controls.awake ? Color.orange : Color.primary.opacity(0.1))
                        .frame(width: 26, height: 26)
                        .overlay {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(controls.awake ? .white : .primary)
                        }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("保持屏幕常亮")).font(.system(size: 12.5, weight: .medium))
                        if let until = controls.awakeUntil {
                            Text(Lf("结束时间 %@", until.formatted(date: .omitted, time: .shortened)))
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        } else if controls.awake {
                            Text(L("持续生效中")).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if controls.awake {
                        Button(L("停止")) { controls.stopAwake() }.controlSize(.small)
                    } else {
                        Menu(L("开启")) {
                            ForEach([30, 60, 120, 240, 0], id: \.self) { minutes in
                                Button(minutes == 0 ? L("直到手动停止") : (minutes < 60 ? L("30 分钟") : Lf("%d 小时", minutes / 60))) {
                                    controls.startAwake(minutes: minutes)
                                }
                            }
                        }
                        .controlSize(.small)
                        .fixedSize()
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))

            if let message = controls.message {
                Text(message).foregroundStyle(.secondary).font(.caption).padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { controls.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in controls.refresh() }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                if controls.awakeUntil.map({ $0 <= Date() }) == true { controls.refresh() }
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.system(size: 12, weight: .medium)).monospacedDigit()
        }
    }
}
