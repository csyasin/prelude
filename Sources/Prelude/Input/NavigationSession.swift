import Foundation
import Observation
import PreludeCore

enum NavigationDirection { case forward, back }

/// A session captures keys immediately. Only the visual reveal waits for a
/// pause in navigation. Keep the last path alive while the panel retracts.
@MainActor @Observable
final class NavigationSession {
    private enum Phase: Equatable { case idle, waiting(Duration), presented }
    private var phase = Phase.idle
    private var navigator = Navigator()
    private(set) var id = 0
    private(set) var direction: NavigationDirection?
    private(set) var invalidCount = 0
    private(set) var keyPressed = false
    @ObservationIgnored private var heldKeys = Set<UInt16>()
    @ObservationIgnored private var expansionTask: Task<Void, Never>?
    @ObservationIgnored var onReveal: (() -> Void)?

    var active: Bool { phase != .idle }
    var waiting: Bool { active && !presented }
    var presented: Bool { phase == .presented }
    var path: [String] { navigator.path }

    func begin(delay: Duration) {
        guard !active else { return }
        id += 1
        direction = nil
        navigator.reset()
        phase = delay > .zero ? .waiting(delay) : .presented
        restartDelay()
    }

    func end() {
        expansionTask?.cancel()
        expansionTask = nil
        phase = .idle
        heldKeys.removeAll()
        keyPressed = false
    }

    func setHeld(_ code: UInt16, down: Bool) {
        if down { heldKeys.insert(code) } else { heldKeys.remove(code) }
        let pressed = !heldKeys.isEmpty
        if pressed != keyPressed { keyPressed = pressed }
    }

    func back() {
        guard active, !path.isEmpty else { return }
        if presented { direction = .back }
        navigator.back()
        restartDelay()
    }

    func press(_ key: String, in config: Configuration) -> PreludeCore.Binding? {
        guard active else { return nil }
        var next = navigator
        switch next.press(key, config: config, keepLevelOnAction: true) {
        case .invalid:
            invalidCount += 1
        case .branch:
            if presented { direction = .forward }
            navigator = next
            restartDelay()
        case .action(let binding):
            return binding
        }
        return nil
    }

    private func restartDelay() {
        guard case .waiting(let delay) = phase else { return }
        expansionTask?.cancel()
        let deadline = ContinuousClock.now + delay
        expansionTask = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) }
            catch { return }
            guard !Task.isCancelled, let self, self.waiting else { return }
            self.expansionTask = nil
            self.phase = .presented
            self.onReveal?()
        }
    }
}
