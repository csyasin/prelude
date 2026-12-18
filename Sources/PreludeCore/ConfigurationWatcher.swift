import Darwin
import Foundation

/// A file source follows the open inode. Directory sources also catch editors
/// that replace the file, and let us reconnect after deletion or a symlink swap.
@MainActor
public final class ConfigurationWatcher {
    private let url: URL
    private let onChange: () -> Void
    private var sources: [DispatchSourceFileSystemObject] = []
    private var fileDescriptor: Int32?
    private var pending: Task<Void, Never>?

    public init(url: URL, onChange: @escaping () -> Void) {
        self.url = url
        self.onChange = onChange
        observe()
    }

    deinit {
        pending?.cancel()
        sources.forEach { $0.cancel() }
    }

    private func observe() {
        let previous = sources
        sources = []
        fileDescriptor = nil
        defer { previous.forEach { $0.cancel() } }

        let parent = url.deletingLastPathComponent()
        var folders = [parent]
        // A dotfiles checkout may link the file itself or its parent directory.
        if let link = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) {
            folders.append(URL(fileURLWithPath: link, relativeTo: parent).deletingLastPathComponent())
        }
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: parent.path)) != nil {
            folders.append(parent.deletingLastPathComponent())
        }

        var watched = Set<URL>()
        for folder in folders {
            var candidate = folder.resolvingSymlinksInPath()
            while watched.insert(candidate).inserted {
                if watch(candidate, directory: true) { break }
                // Keep watching an existing ancestor until the directory returns.
                guard candidate.path != "/" else { break }
                candidate.deleteLastPathComponent()
            }
        }
        _ = watch(url, directory: false)
    }

    private func watch(_ path: URL, directory: Bool) -> Bool {
        let fd = open(path.path, O_EVTONLY | O_CLOEXEC)
        guard fd >= 0 else { return false }
        if !directory { fileDescriptor = fd }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .extend, .attrib, .delete, .rename, .revoke], queue: .main
        )
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            guard let self else { return }
            if directory && self.stillWatchingFile { return }
            self.scheduleReload()
        }
        sources.append(source)
        source.activate()
        return true
    }

    // Ignore unrelated directory activity without opening or reading preluderc.
    private var stillWatchingFile: Bool {
        guard let fd = fileDescriptor else { return false }
        var current = stat(), observed = stat()
        return fstat(fd, &observed) == 0 && stat(url.path, &current) == 0
            && observed.st_dev == current.st_dev && observed.st_ino == current.st_ino
    }

    private func scheduleReload() {
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(80)) }
            catch { return }
            guard let self else { return }
            self.observe()
            self.onChange()
        }
    }
}
