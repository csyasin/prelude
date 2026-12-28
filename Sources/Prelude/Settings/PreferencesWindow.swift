import AppKit
import SwiftUI

@MainActor
final class PreferencesWindow {
    private let controller: NSWindowController

    init(model: AppModel, updater: AppUpdater) {
        let controller = NSHostingController(rootView: PreferencesView(model: model, updater: updater))
        let window = NSWindow(contentViewController: controller)
        window.title = "Prelude Settings"
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        window.styleMask = style.union(.fullSizeContentView)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        // Measure below the window buttons, then include their inset in the full window.
        if let screen = window.screen ?? NSScreen.main {
            var content = NSWindow.contentRect(forFrameRect: screen.visibleFrame, styleMask: style)
            content.size = controller.sizeThatFits(in: content.size)
            window.setContentSize(NSWindow.frameRect(forContentRect: content, styleMask: style).size)
        }
        window.center()
        self.controller = NSWindowController(window: window)
    }

    func show() {
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
