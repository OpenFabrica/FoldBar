import AppKit
import Carbon

extension FoldShortcut {
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let functionKey = event.charactersIgnoringModifiers?.unicodeScalars.first.map {
            (NSF1FunctionKey...NSF20FunctionKey).contains(Int($0.value))
        } ?? false
        guard !flags.isEmpty || functionKey else { return nil }
        keyCode = event.keyCode
        modifiers = flags.rawValue
    }

    private var flags: NSEvent.ModifierFlags { .init(rawValue: modifiers) }

    var carbonModifiers: UInt32 {
        var value = 0
        if flags.contains(.command) { value |= cmdKey }
        if flags.contains(.option) { value |= optionKey }
        if flags.contains(.control) { value |= controlKey }
        if flags.contains(.shift) { value |= shiftKey }
        return UInt32(value)
    }

    var label: String {
        let prefixes: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let keys: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "␣", 51: "⌫", 53: "⎋", 76: "⌤", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        let functionCodes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
        let key: String
        if let index = functionCodes.firstIndex(of: keyCode) {
            key = "F\(index + 1)"
        } else if let special = keys[keyCode] {
            key = special
        } else {
            key = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true)
                .flatMap(NSEvent.init(cgEvent:))?.charactersIgnoringModifiers?.uppercased() ?? String(keyCode)
        }
        return prefixes.filter { flags.contains($0.0) }.map(\.1).joined() + key
    }
}

final class FoldHotKey {
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    func set(_ shortcut: FoldShortcut?) -> Bool {
        clear()
        guard let shortcut else { return true }
        let signature: OSType = 0x46424F4C // FBOL
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        guard InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr, identifier.signature == 0x46424F4C else { return OSStatus(eventNotHandledErr) }
            Unmanaged<FoldHotKey>.fromOpaque(context).takeUnretainedValue().action()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr else { return false }

        let identifier = EventHotKeyID(signature: signature, id: 1)
        let succeeded = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers,
                                            identifier, target, 0, &registration) == noErr
        if !succeeded { clear() }
        return succeeded
    }

    private func clear() {
        if let registration { UnregisterEventHotKey(registration) }
        if let handler { RemoveEventHandler(handler) }
        registration = nil
        handler = nil
    }

    deinit { clear() }
}
