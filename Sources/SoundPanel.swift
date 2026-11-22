import AudioToolbox
import CoreAudio
import SwiftUI

private struct SoundDevice: Identifiable {
    var id: AudioDeviceID
    var name: String
}

@MainActor
private final class SoundControls: ObservableObject {
    static let shared = SoundControls()
    @Published var outputs: [SoundDevice] = []
    @Published var inputs: [SoundDevice] = []
    @Published var output: AudioDeviceID = 0
    @Published var input: AudioDeviceID = 0
    @Published var level: Float32 = 0
    @Published var muted = false
    @Published var canSetLevel = false
    @Published var canMute = false
    @Published var error: String?

    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var volumeSelector = kAudioHardwareServiceDeviceProperty_VirtualMainVolume

    private func address(_ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func read<T: BitwiseCopyable>(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                          _ scope: AudioObjectPropertyScope, _ value: inout T) -> Bool {
        var property = address(selector, scope)
        var size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(device, &property) else { return false }
        return AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr
            && size == MemoryLayout<T>.size
    }

    private func writable(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          _ scope: AudioObjectPropertyScope) -> Bool {
        var property = address(selector, scope)
        var yes = DarwinBoolean(false)
        return AudioObjectHasProperty(device, &property)
            && AudioObjectIsPropertySettable(device, &property, &yes) == noErr && yes.boolValue
    }

    private func list() -> [AudioDeviceID] {
        var property = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &bytes) == noErr, bytes > 0 else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(bytes) / MemoryLayout<AudioDeviceID>.size)
        let status = devices.withUnsafeMutableBytes { buffer in
            AudioObjectGetPropertyData(system, &property, 0, nil, &bytes, buffer.baseAddress!)
        }
        return status == noErr ? Array(devices.prefix(Int(bytes) / MemoryLayout<AudioDeviceID>.size)) : []
    }

    private func name(_ id: AudioDeviceID) -> String {
        var property = address(kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var name: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &name) == noErr,
              let name else { return Lf("设备 %u", id) }
        return name.takeRetainedValue() as String
    }

    func refresh() {
        var nextOutputs = [SoundDevice](), nextInputs = [SoundDevice]()
        for id in list() {
            let item = SoundDevice(id: id, name: name(id))
            var available: UInt32 = 0
            if read(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioDevicePropertyScopeOutput, &available),
               available != 0 { nextOutputs.append(item) }
            if read(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioDevicePropertyScopeInput, &available),
               available != 0 { nextInputs.append(item) }
        }
        outputs = nextOutputs
        inputs = nextInputs
        var device: AudioDeviceID = 0
        output = read(system, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, &device) ? device : 0
        input = read(system, kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, &device) ? device : 0
        var value: Float32 = 0
        let candidates = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar]
        canSetLevel = false
        for selector in candidates where read(output, selector, kAudioDevicePropertyScopeOutput, &value) && value.isFinite {
            level = min(1, max(0, value))
            if writable(output, selector, kAudioDevicePropertyScopeOutput) {
                volumeSelector = selector
                canSetLevel = true
                break
            }
        }
        var mute: UInt32 = 0
        muted = read(output, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput, &mute) && mute != 0
        canMute = writable(output, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
    }

    private func set<T: BitwiseCopyable>(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                         _ scope: AudioObjectPropertyScope, _ value: T) {
        var property = address(selector, scope)
        var copy = value
        let status = AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout<T>.size), &copy)
        error = status == noErr ? nil : Lf("声音设置未生效（%d）", Int(status))
        if status != noErr { refresh() }
    }

    func setLevel(_ value: Double) {
        guard canSetLevel else { return }
        level = Float32(min(1, max(0, value)))
        set(output, volumeSelector, kAudioDevicePropertyScopeOutput, level)
    }

    func toggleMute() {
        guard canMute else { return }
        muted.toggle()
        set(output, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput, UInt32(muted ? 1 : 0))
    }

    func select(_ id: AudioDeviceID, isOutput: Bool) {
        set(system, isOutput ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice,
            kAudioObjectPropertyScopeGlobal, id)
        refresh()
    }
}

/// Custom DuoBar / macOS Control Center volume track with vivid accent fill and elevated white circular thumb.
struct ControlCenterTrackSlider: View {
    @Binding var value: Double
    var enabled: Bool = true
    @State private var dragging = false

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let thumb: CGFloat = 15
            let usable = max(1, width - thumb)
            let clamped = min(1, max(0, value))
            let x = usable * clamped

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.16))
                    .frame(height: 4)
                Capsule()
                    .fill(enabled ? Color.accentColor : Color.secondary.opacity(0.4))
                    .frame(width: max(4, x + thumb / 2), height: 4)
                Circle()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.24), radius: 2, y: 1)
                    .frame(width: thumb, height: thumb)
                    .offset(x: x)
                    .scaleEffect(dragging ? 1.06 : 1)
            }
            .frame(height: thumb)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard enabled else { return }
                        dragging = true
                        let next = (gesture.location.x - thumb / 2) / usable
                        value = min(1, max(0, next))
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(height: 16)
        .opacity(enabled ? 1 : 0.55)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("输出音量"))
        .accessibilityValue("\(Int((value * 100).rounded()))%")
    }
}

/// DuoBar-style unified overview row for Volume.
struct ControlCenterVolumeRow: View {
    @ObservedObject private var sound = SoundControls.shared
    let reading: Reading?
    let isHovered: Bool
    let openDetail: () -> Void

    private var speakerSymbol: String {
        if sound.muted || sound.level <= 0.001 { return "speaker.slash.fill" }
        if sound.level < 0.34 { return "speaker.wave.1.fill" }
        if sound.level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            Button(action: sound.toggleMute) {
                Circle()
                    .fill(sound.muted ? Color.primary.opacity(0.11) : Color.primary.opacity(0.11))
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemName: speakerSymbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(sound.muted ? .secondary : .primary)
                    }
            }
            .buttonStyle(.plain)
            .disabled(!sound.canMute)
            .accessibilityLabel(sound.muted ? L("取消静音") : L("静音"))
            .help(sound.muted ? L("取消静音") : L("静音"))

            VStack(alignment: .leading, spacing: 5) {
                Button(action: openDetail) {
                    HStack(spacing: 6) {
                        Text(L("音量"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(sound.muted ? L("静音") : (sound.canSetLevel ? "\(Int((sound.level * 100).rounded()))%" : (reading?.value ?? L("固定"))))
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.88))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ControlCenterTrackSlider(
                    value: Binding(get: { sound.muted ? 0 : Double(sound.level) }, set: {
                        if sound.muted && $0 > 0 { sound.toggleMute() }
                        sound.setLevel($0)
                    }),
                    enabled: sound.canSetLevel
                )
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.08) : .clear)
        )
        .task {
            while !Task.isCancelled {
                sound.refresh()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }
}

struct CompactVolumeSlider: View {
    @ObservedObject private var sound = SoundControls.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button(action: sound.toggleMute) {
                    Circle()
                        .fill(Color.primary.opacity(0.1))
                        .frame(width: 26, height: 26)
                        .overlay {
                            Image(systemName: sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 12, weight: .semibold))
                        }
                }
                .accessibilityLabel(sound.muted ? L("取消静音") : L("静音"))
                .disabled(!sound.canMute)
                .buttonStyle(.plain)

                ControlCenterTrackSlider(
                    value: Binding(get: { sound.muted ? 0 : Double(sound.level) }, set: {
                        if sound.muted && $0 > 0 { sound.toggleMute() }
                        sound.setLevel($0)
                    }),
                    enabled: sound.canSetLevel
                )

                Text(sound.muted ? L("静音") : (sound.canSetLevel ? "\(Int((sound.level * 100).rounded()))%" : L("固定")))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 34, alignment: .trailing)
            }
            if !sound.canSetLevel {
                Text(L("当前输出设备自行控制音量，无法在系统内调节。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let error = sound.error { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .task {
            while !Task.isCancelled {
                sound.refresh()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }
}

struct SoundPanel: View {
    @ObservedObject private var sound = SoundControls.shared
    @State private var hoveredID: AudioDeviceID?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("输出音量"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                CompactVolumeSlider()
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))

            deviceList(L("输出设备"), symbol: "hifispeaker.fill", devices: sound.outputs, selected: sound.output, isOutput: true)
            deviceList(L("输入设备"), symbol: "mic.fill", devices: sound.inputs, selected: sound.input, isOutput: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func deviceList(_ title: String, symbol: String, devices: [SoundDevice], selected: AudioDeviceID, isOutput: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            if devices.isEmpty {
                Text(L("未检测到设备"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            } else {
                VStack(spacing: 2) {
                    ForEach(devices) { device in
                        let isSelected = device.id == selected
                        Button {
                            sound.select(device.id, isOutput: isOutput)
                        } label: {
                            HStack(spacing: 9) {
                                Circle()
                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.1))
                                    .frame(width: 24, height: 24)
                                    .overlay {
                                        Image(systemName: symbol)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(isSelected ? .white : .primary)
                                    }
                                Text(device.name)
                                    .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(hoveredID == device.id ? Color.primary.opacity(0.08) : .clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { inside in
                            if inside { hoveredID = device.id }
                            else if hoveredID == device.id { hoveredID = nil }
                        }
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            }
        }
    }
}
