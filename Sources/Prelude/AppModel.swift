import AppKit
import SwiftUI
import PreludeCore

struct IslandScreenMetrics: Equatable {
    var notchWidth: CGFloat
    var notchDepth: CGFloat
    var maximumWidth: CGFloat
    var hasNotch: Bool = false
    var maximumToastWidth: CGFloat = 560

    static let fallback = IslandScreenMetrics(notchWidth: 96, notchDepth: 12, maximumWidth: 560)
}

enum InteractionEffect: String, CaseIterable, Identifiable {
    case island, subtitles
    static let preferenceKey = "interactionEffect"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .island: "灵动岛"
        case .subtitles: "HUD"
        }
    }
    var description: String {
        switch self {
        case .island: "从屏幕顶部展开"
        case .subtitles: "右下角悬浮面板"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let expansionDelayKey = "expansionDelayMilliseconds"
    static let defaultExpansionDelay = 200
    @Published private(set) var interactionEffect = InteractionEffect(rawValue: UserDefaults.standard.string(forKey: InteractionEffect.preferenceKey) ?? "") ?? .island
    private(set) var iconResolver = IslandIcon.Resolver()
    private(set) var islandIcons: [String: IslandIcon] = [:]
    @Published var config: Configuration? {
        didSet {
            iconResolver = IslandIcon.Resolver()
            islandIcons = config.map(iconResolver.resolve) ?? [:]
        }
    }
    enum NavigationDirection { case forward, back }
    private(set) var navigationDirection: NavigationDirection?
    @Published private(set) var path: [String] = []
    var menuOptions: [KeyNode] {
        guard let config else { return [] }
        guard !path.isEmpty else { return config.tree }
        return config.nodesByPath[path]?.children ?? []
    }

    var routeLabels: [String] {
        path.indices.map { index in
            config?.nodesByPath[Array(path.prefix(index + 1))]?.label ?? path[index]
        }
    }

    @Published var configError: String?
    @Published var hotkeyError: String?
    private enum Phase: Equatable { case idle, waiting(Duration), presented }
    @Published private var phase = Phase.idle
    private var expansionTask: Task<Void, Never>?
    var active: Bool { phase != .idle }
    var waitingForExpansion: Bool { active && !presented }
    var presented: Bool { phase == .presented }
    @Published private(set) var toast: ToastRequest?
    var completing: Bool { toast != nil }
    @Published private(set) var heldNavigationKeys: Set<UInt16> = []
    @Published var invalidCount = 0
    @Published var islandMetrics = IslandScreenMetrics.fallback
    @Published private(set) var presentationID = 0
    @Published private(set) var navigationSessionID = 0
    @Published private(set) var activationHotkey = Leader()
    @Published private(set) var usesCustomHotkey = false
    let configURL: URL
    let hotkey = GlobalHotkey()
    let runner: ActionRunner?
    var overlays: OverlayController!
    private var navigator = Navigator()
    private var configWatcher: ConfigurationWatcher?
    @Published private(set) var lastContent: Data?
    private var editRevision = 0
    private let loadQueue = DispatchQueue(label: "dev.yasin.prelude.config", qos: .utility)
    private var reading = false
    private var monitor: Any?
    private var externalClickMonitor: Any?
    private var colorObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var pendingToast: ToastRequest?
    private var deferredReload = false
    private let preview: Bool
    var onShowPreferences: (() -> Void)?

    init() {
        UserDefaults.standard.register(defaults: [Self.expansionDelayKey: Self.defaultExpansionDelay])
        preview = CommandLine.arguments.contains("--preview")
        runner = preview ? nil : ActionRunner()
        if let index = CommandLine.arguments.firstIndex(of: "--config"), CommandLine.arguments.count > index + 1 {
            configURL = URL(fileURLWithPath: CommandLine.arguments[index + 1])
        } else {
            configURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/prelude/preluderc")
        }
        UserDefaults.standard.set(interactionEffect.rawValue, forKey: InteractionEffect.preferenceKey)
        overlays = OverlayController(model: self)
        hotkey.onPress = { [weak self] in
            MainActor.assumeIsolated { self?.toggle() }
        }
        runner?.onError = { [weak self] error in self?.showError(error) }
    }
    func start() {
        colorObserver = NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        configureHotkey()
        do {
            if !FileManager.default.fileExists(atPath: configURL.path) {
                try FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard let bundled = (Bundle.main.url(forResource: "preluderc", withExtension: nil) ?? Bundle.module.url(forResource: "preluderc", withExtension: nil)) else { throw ConfigError("缺少默认配置资源。") }
                // Copy rather than overwrite, including if another instance created the file meanwhile.
                try FileManager.default.copyItem(at: bundled, to: configURL)
            }
        } catch { configError = error.localizedDescription }
        configWatcher = ConfigurationWatcher(url: configURL) { [weak self] in self?.reload() }
        reload(force: true, synchronous: true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.active, !self.completing else { return event }
            if event.type == .keyUp {
                self.heldNavigationKeys.remove(event.keyCode)
                return nil
            }
            if event.type != .keyDown { return event }
            if !event.isARepeat { self.heldNavigationKeys.insert(event.keyCode) }
            self.handle(event)
            return nil
        }
        externalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.completing else { return }
                self.dismiss()
            }
        }
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
        if preview { activate() }
    }
    private func configureHotkey() {
        let preferred = HotkeyPreference.load()
        let selected = preferred ?? Leader()
        activationHotkey = selected
        usesCustomHotkey = preferred != nil
        guard !preview else { return }
        do {
            try hotkey.register(selected)
            hotkeyError = nil
        } catch {
            guard preferred != nil else {
                hotkeyError = error.localizedDescription
                return
            }
            do {
                let fallback = Leader()
                try hotkey.register(fallback)
                HotkeyPreference.clear()
                activationHotkey = fallback
                usesCustomHotkey = false
                hotkeyError = "自定义快捷键不可用，已恢复默认值：\(error.localizedDescription)"
            } catch {
                hotkeyError = error.localizedDescription
            }
        }
    }
    func reload(force: Bool = false, synchronous: Bool = false) {
        // An event may arrive during navigation or while a previous read is in flight.
        guard !active, !reading else { deferredReload = true; return }
        reading = true
        let url = configURL
        let previous = force || deferredReload ? nil : lastContent
        deferredReload = false
        let load = { () -> (Data?, Result<Configuration, Error>?) in
            do {
                let data = try Data(contentsOf: url)
                if data == previous { return (data, nil) }
                guard let text = String(data: data, encoding: .utf8) else { throw ConfigError("配置必须使用 UTF-8 编码。") }
                return (data, Result { try Configuration.parse(text) })
            } catch { return (nil, .failure(error)) }
        }
        if synchronous {
            let (data, result) = load()
            reading = false
            accept(data: data, result: result)
        } else {
            let revision = editRevision
            loadQueue.async { [weak self] in
                let (data, result) = load()
                DispatchQueue.main.async {
                    guard let self else { return }
                    // A read that started before an editor save may contain the old file.
                    self.reading = false
                    if self.deferredReload {
                        self.reload()
                    } else if revision == self.editRevision {
                        self.accept(data: data, result: result)
                    }
                }
            }
        }
    }
    func saveSequences(_ document: SequenceDocument, replacing expected: Data) throws -> Data {
        let data = try document.save(to: configURL, replacing: expected)
        editRevision += 1
        if active {
            lastContent = data
            deferredReload = true
        } else {
            accept(data: data, result: Result { try Configuration.parse(String(decoding: data, as: UTF8.self)) })
        }
        return data
    }
    private func accept(data: Data?, result: Result<Configuration, Error>?) {
        guard !active else { deferredReload = true; return }
        if lastContent != data { lastContent = data }
        guard let result else { return }
        do {
            let candidate = try result.get()
            config = candidate
            configError = nil
            overlays.prepare()
        } catch {
            configError = error.localizedDescription
        }
    }
    func setInteractionEffect(_ effect: InteractionEffect) {
        guard effect != interactionEffect else { return }
        dismiss()
        overlays.resetPresentation()
        toast = nil
        interactionEffect = effect
        UserDefaults.standard.set(effect.rawValue, forKey: InteractionEffect.preferenceKey)
        overlays.prepare()
    }
    func toggle() { active && !completing ? dismiss() : activate() }
    func beginPresentation() { presentationID += 1 }
    func activate() {
        expansionTask?.cancel()
        let delay = max(0, UserDefaults.standard.integer(forKey: Self.expansionDelayKey))
        heldNavigationKeys.removeAll()
        navigationSessionID += 1
        navigationDirection = nil
        navigator.reset(); path = []; toast = nil
        phase = delay == 0 ? .presented : .waiting(.milliseconds(delay))
        restartExpansionDelay()
        overlays.captureKeyboard()
        if presented { overlays.reveal() }
    }

    // Only the visual reveal waits for a pause. Never reset the navigation path here.
    private func restartExpansionDelay() {
        guard case .waiting(let delay) = phase else { return }
        expansionTask?.cancel()
        let deadline = ContinuousClock.now + delay
        expansionTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) }
            catch { return }
            guard !Task.isCancelled, let self, self.waitingForExpansion else { return }
            self.expansionTask = nil
            self.phase = .presented
            self.overlays.reveal()
        }
    }
    func dismiss() {
        guard active else { return }
        let wasWaiting = waitingForExpansion
        expansionTask?.cancel()
        expansionTask = nil
        phase = .idle
        heldNavigationKeys.removeAll()
        if wasWaiting {
            // No entrance means there will be no closing animation callback.
            overlays.resetPresentation()
            didFinishHiding()
        } else {
            overlays.hide()
        }
        if deferredReload { reload() }
    }
    private func handle(_ event: NSEvent) {
        let shortcutModifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 43, shortcutModifiers == .command {
            dismiss()
            onShowPreferences?()
            return
        }
        if event.keyCode == 53 { dismiss(); return }
        guard !completing else { return }
        if event.keyCode == 51 || event.keyCode == 117 {
            if navigator.path.isEmpty {
                dismiss()
                return
            }
            navigator.back()
            didNavigate()
            return
        }
        guard !event.isARepeat else { return }
        // Accept rapid sequences even before the leader modifiers have been released.
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        let allowed = activationHotkey.modifiers.reduce(NSEvent.ModifierFlags()) {
            $0.union(["command": NSEvent.ModifierFlags.command, "control": .control, "option": .option, "shift": .shift][$1] ?? [])
        }
        guard modifiers.subtracting(allowed).isEmpty else { return }
        guard UInt32(event.keyCode) != KeyNames.codes["tab"] else { return }
        // charactersIgnoringModifiers avoids depending on an input method composition session.
        guard let key = event.charactersIgnoringModifiers?.lowercased(), key.count == 1 else { return }
        press(key)
    }
    private func didNavigate() {
        if presented {
            navigationDirection = navigator.path.count > path.count ? .forward : .back
        }
        path = navigator.path
        restartExpansionDelay()
    }

    func press(_ key: String) {
        guard let config, active, !completing else { return }
        switch navigator.press(key, config: config) {
        case .invalid:
            invalidCount += 1
        case .branch:
            didNavigate()
        case .action(let binding):
            // Keep the parent menu in place until the overlay has closed.
            dismiss()
            runner?.run(binding.action, label: binding.label)
        }
    }

    func showToast(_ request: ToastRequest) {
        // A notification must not take away an in-progress keyboard route.
        guard !active || completing else {
            pendingToast = request
            return
        }
        pendingToast = nil
        heldNavigationKeys.removeAll()
        toast = request
        phase = .presented
        overlays.showNotification()
        dismissCompletion(after: request.duration)
    }

    func didFinishHiding() {
        guard !active else { return }
        // Keep the last frame intact until the shell has fully retracted.
        toast = nil
        guard let request = pendingToast else { return }
        pendingToast = nil
        showToast(request)
    }

    private func dismissCompletion(after seconds: Double) {
        let completedPresentation = presentationID
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.active, self.completing,
                  self.presentationID == completedPresentation else { return }
            self.dismiss()
        }
    }
    func openConfig() {
        dismiss()
        NSWorkspace.shared.open([configURL], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration())
    }
    func setActivationHotkey(_ leader: Leader) throws {
        guard KeyNames.codes[leader.key] != nil,
              Set(leader.modifiers).count == leader.modifiers.count,
              leader.modifiers.allSatisfy({ ["control", "option", "shift", "command"].contains($0) }),
              !leader.modifiers.isEmpty || leader.isFunctionKey else {
            throw ConfigError("普通按键至少需要一个修饰键；F1–F20 可以单独使用。")
        }
        guard !(leader.key == "," && leader.modifiers == ["command"]) else {
            throw ConfigError("⌘, 已保留用于打开偏好设置，请选择其他激活快捷键。")
        }
        if !preview { try hotkey.register(leader) }
        HotkeyPreference.save(leader)
        activationHotkey = leader
        usesCustomHotkey = true
        hotkeyError = nil
    }
    func resetActivationHotkey() throws {
        let fallback = Leader()
        if !preview { try hotkey.register(fallback) }
        HotkeyPreference.clear()
        activationHotkey = fallback
        usesCustomHotkey = false
        hotkeyError = nil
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
    func stop() {
        expansionTask?.cancel()
        pendingToast = nil
        configWatcher = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let externalClickMonitor { NSEvent.removeMonitor(externalClickMonitor) }
        if let colorObserver { NotificationCenter.default.removeObserver(colorObserver) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        overlays.hide()
    }
}
