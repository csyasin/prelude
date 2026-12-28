import AppKit
import Combine

/// Keep AppKit event registration separate from interpreting the key sequence.
@MainActor
final class NavigationMonitor {
    private var local: Any?
    private var externalClick: Any?
    private var observers = Set<AnyCancellable>()

    func start(model: AppModel) {
        local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak model] event in
            guard let model, model.navigation.active else { return event }
            // A continuous action may open a modal failure alert. Give it input,
            // but still release held keys so the edge light can settle.
            let showingAlert = NSApp.modalWindow != nil
            if event.type == .keyUp {
                model.navigation.setHeld(event.keyCode, down: false)
                return showingAlert ? event : nil
            }
            guard !showingAlert else { return event }
            if !event.isARepeat { model.navigation.setHeld(event.keyCode, down: true) }
            let settings = model.shortcuts
            if let command = event.navigationCommand(leader: settings.leader, continuous: settings.continuous,
                                                      isBound: model.isBound) {
                model.handle(command)
            }
            return nil
        }
        externalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak model] _ in
            guard let model, model.navigation.active else { return }
            let session = model.navigation.id
            Task { @MainActor [weak model] in
                if model?.navigation.id == session { model?.dismiss() }
            }
        }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak model] _ in model?.dismiss() }
            .store(in: &observers)
    }

    func stop() {
        if let local { NSEvent.removeMonitor(local) }
        if let externalClick { NSEvent.removeMonitor(externalClick) }
        local = nil
        externalClick = nil
        observers.removeAll()
    }
}
