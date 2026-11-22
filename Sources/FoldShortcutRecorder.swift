import AppKit
import SwiftUI

struct FoldShortcutRecorder: View {
    @Binding var shortcut: FoldShortcut?
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if monitor == nil { record() }
                else { stop() }
            } label: {
                Text(monitor != nil ? L("按下快捷键") : shortcut?.label ?? L("录制快捷键"))
            }
            .accessibilityLabel(L("折叠快捷键"))

            if shortcut != nil && monitor == nil {
                Button {
                    shortcut = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("清除快捷键"))
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func record() {
        guard let window = NSApp.keyWindow else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === window else { return event }
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stop()
            } else if let next = FoldShortcut(event: event) {
                shortcut = next
                stop()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
