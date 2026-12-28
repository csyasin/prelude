import AppKit
import Observation
import PreludeCore

/// Coordinates the lifetime of a navigation session. File I/O, Carbon hotkeys
/// and panel presentation each own their state and cleanup.
@MainActor @Observable
final class AppModel {
    static let expansionDelayKey = "expansionDelayMilliseconds"
    static let defaultExpansionDelay = 200

    let files: ConfigurationStore
    let shortcuts: ShortcutSettings
    let navigation = NavigationSession()
    let runner: ActionRunner?
    private let monitor = NavigationMonitor()
    private let activationSound: ActivationSound?
    private(set) var menu = MenuCatalog()
    private(set) var interactionEffect: InteractionEffect
    var islandMetrics = IslandScreenMetrics.fallback
    @ObservationIgnored private(set) lazy var overlays = OverlayController(model: self)
    @ObservationIgnored var onShowPreferences: (() -> Void)?

    var page: MenuPage { menu.page(at: navigation.path) }

    init(options: LaunchOptions) {
        files = ConfigurationStore(url: options.configURL)
        shortcuts = ShortcutSettings(preview: options.preview)
        activationSound = options.preview ? nil : ActivationSound()
        runner = options.preview ? nil : ActionRunner()
        let defaults = UserDefaults.standard
        defaults.register(defaults: [Self.expansionDelayKey: Self.defaultExpansionDelay])
        let stored = defaults.string(forKey: InteractionEffect.preferenceKey) ?? ""
        interactionEffect = InteractionEffect(rawValue: stored) ?? .island
        if stored != interactionEffect.rawValue {
            defaults.set(interactionEffect.rawValue, forKey: InteractionEffect.preferenceKey)
        }

        files.onLoad = { [weak self] config in
            guard let self else { return }
            self.menu = MenuCatalog(config)
            self.overlays.prepareIfNeeded()
        }
        navigation.onReveal = { [weak self] in self?.overlays.reveal() }
        runner?.onError = { [weak self] in self?.showError($0) }
    }

    func start() {
        shortcuts.start { [weak self] in
            MainActor.assumeIsolated { self?.activate(fromLeader: true) }
        }
        files.start()
        monitor.start(model: self)
        if runner == nil { activate() }
    }

    func stop() {
        navigation.end()
        shortcuts.suspend()
        files.stop()
        monitor.stop()
        overlays.stop()
    }

    func setInteractionEffect(_ effect: InteractionEffect) {
        guard effect != interactionEffect else { return }
        dismiss()
        overlays.resetPresentation()
        interactionEffect = effect
        UserDefaults.standard.set(effect.rawValue, forKey: InteractionEffect.preferenceKey)
        overlays.prepare()
    }

    func activate(fromLeader: Bool = false) {
        guard !navigation.active else { return }
        shortcuts.suspend()
        files.pause()
        let delay = max(0, UserDefaults.standard.integer(forKey: Self.expansionDelayKey))
        navigation.begin(delay: .milliseconds(delay))
        if fromLeader && shortcuts.activationSoundEnabled { activationSound?.play() }
        overlays.captureKeyboard()
    }

    func dismiss() {
        guard navigation.active else { return }
        let waiting = navigation.waiting
        navigation.end()
        shortcuts.resume()
        // A never-revealed panel has no closing animation callback.
        if waiting { overlays.resetPresentation() } else { overlays.hide() }
        files.resume()
    }

    func isBound(_ key: String) -> Bool {
        files.configuration?.nodesByPath[navigation.path + [key]] != nil
    }

    func handle(_ command: NavigationCommand) {
        guard navigation.active else { return }
        switch command {
        case .preferences:
            dismiss()
            onShowPreferences?()
        case .dismiss:
            dismiss()
        case .back:
            if navigation.path.isEmpty { dismiss() } else { navigation.back() }
        case .key(let key, let keepOpen):
            guard let config = files.configuration, let binding = navigation.press(key, in: config) else { return }
            if !keepOpen { dismiss() }
            runner?.run(binding.action, label: binding.label)
        }
    }

    func openConfig() {
        dismiss()
        NSWorkspace.shared.open([files.url], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }

    func showError(_ text: String) {
        let alert = NSAlert()
        alert.messageText = "Prelude"
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
