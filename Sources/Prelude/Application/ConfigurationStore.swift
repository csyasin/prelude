import Foundation
import Observation
import PreludeCore

/// The editor sees the latest bytes, including an invalid draft. Navigation
/// keeps the last valid tree and never changes configuration mid-sequence.
@MainActor @Observable
final class ConfigurationStore {
    let url: URL
    private(set) var content: Data?
    private(set) var configuration: Configuration?
    private(set) var errorMessage: String?
    var blockingError: String? { configuration == nil ? errorMessage : nil }
    var reloadWarning: String? { configuration != nil ? errorMessage : nil }

    @ObservationIgnored var onLoad: ((Configuration) -> Void)?

    @ObservationIgnored private var watcher: ConfigurationWatcher?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    private var paused = false
    private var reloadPending = false

    init(url: URL) {
        self.url = url
    }

    func start() {
        do {
            try installDefaultIfNeeded()
        } catch {
            errorMessage = error.localizedDescription
        }
        watcher = ConfigurationWatcher(url: url) { [weak self] in self?.reload() }
        // The very first shortcut must work as soon as launch completes.
        accept(Self.read(url))
    }

    private func installDefaultIfNeeded() throws {
        let files = FileManager.default
        guard !files.fileExists(atPath: url.path) else { return }
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let bundled = Bundle.main.url(forResource: "preluderc", withExtension: nil)
                ?? Bundle.module.url(forResource: "preluderc", withExtension: nil) else {
            throw ConfigError("缺少默认配置资源。")
        }
        // copyItem refuses to overwrite a file created meanwhile by another instance.
        try files.copyItem(at: bundled, to: url)
    }

    func stop() {
        watcher = nil
        cancelRead()
    }

    func pause() {
        paused = true
        if readTask != nil {
            cancelRead()
            reloadPending = true
        }
    }

    func resume() {
        paused = false
        if reloadPending {
            reloadPending = false
            reload(force: true)
        }
    }

    func reload(force: Bool = false) {
        guard !paused else { reloadPending = true; return }
        let previous = force || readTask != nil ? nil : content
        cancelRead()
        readTask = Task { [weak self, url] in
            guard !Task.isCancelled else { return }
            let loaded = await Task.detached(priority: .utility) {
                Self.read(url, skipping: previous)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.readTask = nil
            self.accept(loaded)
        }
    }

    /// A confirmed discard can race the file watcher's debounce interval.
    func refreshFromDisk() {
        let previous = readTask == nil ? content : nil
        cancelRead()
        accept(Self.read(url, skipping: previous))
    }

    func save(_ document: SequenceDocument, replacing expected: Data) throws -> Data {
        let saved = try document.saveConfiguration(to: url, replacing: expected)
        // A read started before this write must never restore stale bytes.
        cancelRead()
        accept(.parsed(saved.data, saved.configuration))
        return saved.data
    }

    private func cancelRead() {
        readTask?.cancel()
        readTask = nil
    }

    private enum Load: Sendable {
        case unchanged
        case parsed(Data, Configuration)
        case failed(Data?, String)
    }

    private nonisolated static func read(_ url: URL, skipping previous: Data? = nil) -> Load {
        do {
            let data = try Data(contentsOf: url)
            guard data != previous else { return .unchanged }
            guard let text = String(data: data, encoding: .utf8) else {
                return .failed(nil, "配置必须使用 UTF-8 编码。")
            }
            do {
                return .parsed(data, try Configuration.parse(text))
            } catch {
                return .failed(data, error.localizedDescription)
            }
        } catch {
            return .failed(nil, error.localizedDescription)
        }
    }

    private func accept(_ load: Load) {
        // The editor always sees the latest bytes. Keep the active session
        // on its original menu and diagnostics until navigation finishes.
        switch load {
        case .unchanged:
            return
        case .failed(let data, let message):
            content = data
            if !paused { errorMessage = message }
        case .parsed(let data, let config):
            content = data
            if !paused {
                configuration = config
                errorMessage = nil
                onLoad?(config)
            }
        }
        if paused { reloadPending = true }
    }
}
