import SwiftUI

enum EdgeLightPreference {
    static let enabledKey = "appearance.edgeLightEnabled"
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
}

struct GlobalEdgeLightView: View {
    let navigation: NavigationSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var running = false
    @State private var visible = false
    @State private var stopTask: Task<Void, Never>?

    var body: some View {
        FlowingEdgeLight(active: running, reduceMotion: reduceMotion, pressed: navigation.keyPressed)
            .opacity(visible ? 1 : 0)
            .accessibilityHidden(true)
            .onChange(of: navigation.active, initial: true) { _, _ in synchronize() }
            .onDisappear { stopTask?.cancel() }
    }

    private func synchronize() {
        stopTask?.cancel()
        if navigation.active {
            running = true
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { visible = true }
        } else {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { visible = false }
            guard running else { return }
            stopTask = Task { @MainActor in
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(210)) }
                guard !Task.isCancelled, !navigation.active else { return }
                running = false
            }
        }
    }
}
