import AppKit
import Carbon
import Observation

@MainActor @Observable
final class ShortcutRecorder {
    private(set) var isRecording = false
    private(set) var modifiers: [ShortcutModifier] = []
    private var warning: String?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var resignObserver: NSObjectProtocol?

    var hint: String {
        warning ?? (isRecording ? "按下新的组合键，按 Esc 取消" : "按下快捷键唤醒 Prelude")
    }

    func start(onChange: @escaping (Leader) -> Void) {
        guard !isRecording else { return }
        // The click can arrive before an accessory app has a key window.
        let window = NSApp.currentEvent?.window ?? NSApp.keyWindow
        isRecording = true
        // Listen only while this window is recording, before menu shortcuts fire.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel() }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]) {
            [weak self, weak window] event in
            guard let self else { return event }
            guard event.type == .flagsChanged || event.type == .keyDown,
                  window == nil || event.window == nil || event.window === window else {
                self.cancel()
                return event
            }
            self.modifiers = Leader.modifiers(for: event.modifierFlags)
            self.warning = nil
            guard event.type == .keyDown else { return event }
            guard !event.isARepeat else { return nil }
            if event.keyCode == kVK_Escape {
                self.cancel()
                return nil
            }
            guard let key = KeyNames.names[UInt32(event.keyCode)] else {
                self.warning = "暂不支持这个按键，请换一个"
                return nil
            }
            let candidate = Leader(key: key, modifiers: self.modifiers)
            guard !self.modifiers.isEmpty || candidate.isFunctionKey else {
                self.warning = "请同时按住 ⌃、⌥、⇧ 或 ⌘"
                return nil
            }
            self.cancel()
            onChange(candidate)
            return nil
        }
    }

    func cancel() {
        guard isRecording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        monitor = nil
        resignObserver = nil
        modifiers = []
        warning = nil
        isRecording = false
    }
}
