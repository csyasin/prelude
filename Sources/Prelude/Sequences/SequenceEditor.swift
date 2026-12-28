import SwiftUI
import PreludeCore

@MainActor @Observable
final class SequenceEditor {
    private var document: SequenceDocument?
    private(set) var path: [UUID] = []
    private(set) var navigationDirection: NavigationDirection?
    var selection: UUID?
    private(set) var problem: String?
    private(set) var dirty = false
    private(set) var conflict = false
    private var source: Data?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private weak var files: ConfigurationStore?

    var loaded: Bool { document != nil }
    var ancestors: [SequenceEntry] {
        var result: [SequenceEntry] = []
        var children = document?.entries ?? []
        for id in path {
            guard let group = children.first(where: { $0.id == id }) else { break }
            result.append(group)
            children = group.children
        }
        return result
    }
    var items: [SequenceEntry] { entries(at: path) }
    var selected: SequenceEntry? { items.first { $0.id == selection } }

    func sync(_ files: ConfigurationStore, discard: Bool = false) {
        self.files = files
        if discard { files.refreshFromDisk() }
        if !discard, source == files.content, loaded {
            if conflict {
                conflict = false
                save()
            }
            return
        }
        pending?.cancel()
        if dirty && !discard {
            markConflict()
            return
        }
        let location = ancestors.map(\.key)
        let key = selected?.key
        source = files.content
        conflict = false
        dirty = false
        navigationDirection = nil
        path = []
        selection = nil
        do {
            guard let source, let text = String(data: source, encoding: .utf8) else {
                throw ConfigError(files.errorMessage ?? "无法读取 UTF-8 配置文件。")
            }
            document = try SequenceDocument(text)
            for component in location {
                guard let group = items.first(where: { $0.key == component && $0.isGroup }) else { break }
                path.append(group.id)
            }
            if path.count == location.count, let key {
                selection = items.first { $0.key == key && !$0.isGroup }?.id
            }
            problem = nil
        } catch {
            document = nil
            problem = error.localizedDescription
        }
    }

    func enter(_ item: SequenceEntry) {
        guard item.isGroup else { return }
        navigationDirection = .forward
        path.append(item.id)
        selection = nil
    }

    func back(to depth: Int) {
        guard path.indices.contains(depth) else { return }
        navigationDirection = .back
        selection = path[depth]
        path.removeSubrange(depth...)
    }

    private func change(at parent: [UUID]? = nil, _ transform: (inout [SequenceEntry]) -> Void) {
        let route = (parent ?? path)[...]
        guard document?.entries.change(at: route, transform) == true else { return }
        dirty = true
        pending?.cancel()
        guard !conflict else { return }
        problem = nil
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func markConflict() {
        conflict = true
        problem = "文件已在外部修改，已暂停同步。请先保留需要的草稿，再重新载入。"
    }

    func save() {
        pending?.cancel()
        pending = nil
        guard dirty, !conflict, let files, let document, let source else { return }
        do {
            self.source = try files.save(document, replacing: source)
            dirty = false
            problem = nil
        } catch is SequenceDocument.ExternalEdit {
            markConflict()
            files.refreshFromDisk()
        } catch {
            problem = error.localizedDescription
        }
    }

    // The current breadcrumb is one level above the visible children.
    private func parentPath(for item: SequenceEntry) -> [UUID] {
        path.last == item.id ? Array(path.dropLast()) : path
    }

    private func entries(at parent: [UUID]) -> [SequenceEntry] {
        parent.reduce(document?.entries ?? []) { items, id in
            items.first { $0.id == id }?.children ?? []
        }
    }

    func otherOwner(of key: String, for item: SequenceEntry) -> String? {
        entries(at: parentPath(for: item)).first { $0.id != item.id && $0.key == key }?.displayName
    }

    func binding(for item: SequenceEntry, indexHint: Int? = nil) -> SwiftUI.Binding<SequenceEntry> {
        let parent = parentPath(for: item)
        // List rows already know their index. Fall back to the stable ID when
        // a drag, deletion or a popover outlives the original row position.
        func index(in siblings: [SequenceEntry]) -> Int? {
            if let indexHint, siblings.indices.contains(indexHint), siblings[indexHint].id == item.id {
                return indexHint
            }
            return siblings.firstIndex { $0.id == item.id }
        }
        return SwiftUI.Binding(get: {
            let siblings = self.entries(at: parent)
            guard let i = index(in: siblings) else { return item }
            return siblings[i]
        }, set: { value in
            guard let i = index(in: self.entries(at: parent)) else { return }
            self.change(at: parent) { $0[i] = value }
        })
    }

    func add(_ entry: SequenceEntry) {
        change { $0.append(entry) }
        if entry.isGroup { enter(entry) } else { selection = entry.id }
    }

    func delete(_ item: SequenceEntry) {
        // A breadcrumb belongs to its parent. Only navigate after confirmation.
        if path.last == item.id { back(to: path.count - 1) }
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        change { $0.remove(at: index) }
        if selection == item.id {
            selection = items.indices.contains(index) ? items[index].id : items.last?.id
        }
    }

    func move(_ offsets: IndexSet, to destination: Int) {
        change { $0.move(fromOffsets: offsets, toOffset: destination) }
    }
}

private extension Array where Element == SequenceEntry {
    mutating func change(at path: ArraySlice<UUID>, _ transform: (inout [SequenceEntry]) -> Void) -> Bool {
        guard let id = path.first else {
            transform(&self)
            return true
        }
        guard let index = firstIndex(where: { $0.id == id }) else { return false }
        return self[index].children.change(at: path.dropFirst(), transform)
    }
}
