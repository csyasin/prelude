import AppKit
import SwiftUI

private final class KeyPanel: NSPanel {
    var onShowPreferences: (() -> Void)?
    var acceptsNavigationFocus = true
    override var canBecomeKey: Bool { acceptsNavigationFocus }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.opensPreferences {
            onShowPreferences?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class TransparentHostingView<Content: View>: NSHostingView<Content> {
    override var isOpaque: Bool { false }
}

@MainActor
final class OverlayController: NSObject, NSWindowDelegate {
    private unowned let model: AppModel
    private var panel: KeyPanel?
    private var lightPanel: NSPanel?

    init(model: AppModel) {
        self.model = model
    }

    func prepareIfNeeded() {
        if panel == nil { prepare() }
    }

    /// Warm the hosting views before the next leader event.
    func prepare() {
        if panel == nil {
            let panel = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            configure(panel, level: 2, content: InteractionView(model: model))
            panel.delegate = self
            panel.title = "Prelude"
            panel.contentView?.wantsLayer = true
            panel.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
            panel.contentView?.layer?.isOpaque = false
            panel.onShowPreferences = { [weak model] in model?.handle(.preferences) }
            self.panel = panel
        }
        prepareEdgeLight()
        position()
        panel?.contentView?.layoutSubtreeIfNeeded()
        if model.interactionEffect == .subtitles { panel?.contentView?.displayIfNeeded() }
    }

    // A disabled light should not allocate or order a full-screen backing surface.
    private func prepareEdgeLight() {
        guard EdgeLightPreference.isEnabled else {
            lightPanel?.orderOut(nil)
            lightPanel = nil
            return
        }
        guard lightPanel == nil else { return }
        let light = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        configure(light, level: 1, content: GlobalEdgeLightView(navigation: model.navigation))
        lightPanel = light
    }

    private func configure(_ panel: NSPanel, level: Int, content: some View) {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + level)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        let host = TransparentHostingView(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
    }

    private func position() {
        let cursor = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(cursor, $0.frame, false) })
                ?? NSScreen.main else { return }
        lightPanel?.setFrame(screen.frame, display: false)
        if model.interactionEffect == .subtitles {
            panel?.setFrame(screen.frame, display: false)
            return
        }
        let placement = OverlayPlacement(screen: screen.frame, topInset: screen.safeAreaInsets.top,
                                         left: screen.auxiliaryTopLeftArea ?? .zero,
                                         right: screen.auxiliaryTopRightArea ?? .zero,
                                         largestGroupSize: model.files.configuration?.largestGroupSize ?? 0)
        if model.islandMetrics != placement.metrics { model.islandMetrics = placement.metrics }
        panel?.setFrame(placement.frame, display: false)
    }

    func captureKeyboard() {
        // Order out a retracting panel before asking AppKit to return focus.
        if panel?.isVisible == true { orderOut() }
        prepare()
        guard let panel else { return }
        panel.contentView?.isHidden = model.navigation.waiting
        panel.acceptsNavigationFocus = true
        lightPanel?.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
    }

    func reveal() {
        panel?.contentView?.isHidden = false
    }

    func windowDidResignKey(_ notification: Notification) {
        // A command failure can present a modal alert during continuous execution.
        Task { @MainActor [weak self] in
            guard let self, let panel = self.panel, panel.acceptsNavigationFocus,
                  !panel.isKeyWindow, NSApp.modalWindow == nil else { return }
            self.model.dismiss()
        }
    }

    func resetPresentation() {
        releaseFocus()
        orderOut()
    }

    func hide() {
        releaseFocus()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { orderOut() }
    }

    private func releaseFocus() {
        panel?.resignKey()
        panel?.acceptsNavigationFocus = false
    }

    private func orderOut() {
        lightPanel?.orderOut(nil)
        panel?.orderOut(nil)
    }

    func finishHiding(presentationID: Int) {
        guard !model.navigation.active, model.navigation.id == presentationID else { return }
        orderOut()
    }

    func stop() {
        panel?.delegate = nil
        resetPresentation()
        panel?.contentView = nil
        panel = nil
        lightPanel = nil
    }
}

private struct InteractionView: View {
    let model: AppModel

    var body: some View {
        if !model.navigation.waiting {
            switch model.interactionEffect {
            case .island: IslandView(model: model)
            case .subtitles: HUDView(model: model).id(model.navigation.id)
            }
        }
    }
}
