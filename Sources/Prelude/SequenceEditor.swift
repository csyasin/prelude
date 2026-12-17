import SwiftUI
import PreludeCore

@MainActor
final class SequenceEditor: ObservableObject {
    @Published private var document: SequenceDocument?
    @Published private(set) var path: [UUID] = []
    @Published var selection: UUID?
    @Published private(set) var problem: String?
    @Published private(set) var dirty = false
    @Published private(set) var conflict = false
    private var source: Data?
    private var pending: Task<Void, Never>?
    private weak var model: AppModel?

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
    var items: [SequenceEntry] { ancestors.last?.children ?? document?.entries ?? [] }
    var selected: SequenceEntry? { items.first { $0.id == selection } }

    func sync(_ model: AppModel, discard: Bool = false) {
        self.model = model
        if !discard, source == model.lastContent, loaded {
            if conflict {
                conflict = false
                save()
            }
            return
        }
        pending?.cancel()
        if dirty && !discard {
            conflict = true
            problem = "文件已在外部修改，已暂停同步。请先保留需要的草稿，再重新载入。"
            return
        }
        let location = ancestors.map(\.key)
        let key = selected?.key
        source = model.lastContent
        conflict = false
        dirty = false
        path = []
        selection = nil
        do {
            guard let source, let text = String(data: source, encoding: .utf8) else {
                throw ConfigError(model.configError ?? "无法读取 UTF-8 配置文件。")
            }
            document = try SequenceDocument(text)
            for component in location {
                guard let group = items.first(where: { $0.key == component && $0.isGroup }) else { break }
                path.append(group.id)
            }
            selection = items.first(where: { $0.key == key })?.id ?? items.first?.id
            problem = nil
        } catch {
            document = nil
            problem = error.localizedDescription
        }
    }

    func enter(_ item: SequenceEntry) {
        guard item.isGroup else { return }
        path.append(item.id)
        selection = items.first?.id
    }

    func back(to depth: Int) {
        guard path.indices.contains(depth) else { return }
        selection = path[depth]
        path.removeSubrange(depth...)
    }

    private func change(_ transform: (inout [SequenceEntry]) -> Void) {
        guard document != nil else { return }
        func update(_ entries: inout [SequenceEntry], path: ArraySlice<UUID>) {
            if let id = path.first {
                guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
                update(&entries[index].children, path: path.dropFirst())
            } else {
                transform(&entries)
            }
        }
        let route = path[...]
        update(&document!.entries, path: route)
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

    func save() {
        pending?.cancel()
        guard dirty, !conflict, let model, let document, let source else { return }
        do {
            self.source = try model.saveSequences(document, replacing: source)
            dirty = false
            problem = nil
        } catch { problem = error.localizedDescription }
    }

    func binding(for item: SequenceEntry) -> SwiftUI.Binding<SequenceEntry> {
        Binding(get: { self.items.first { $0.id == item.id } ?? item }, set: { value in
            guard let index = self.items.firstIndex(where: { $0.id == item.id }) else { return }
            self.change { $0[index] = value }
        })
    }

    func add(group: Bool = false) {
        let entry = SequenceEntry(isGroup: group)
        change { $0.append(entry) }
        selection = entry.id
    }

    func delete(_ item: SequenceEntry) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        change { $0.remove(at: index) }
        selection = items.indices.contains(index) ? items[index].id : items.last?.id
    }

    func move(_ offsets: IndexSet, to destination: Int) {
        change { $0.move(fromOffsets: offsets, toOffset: destination) }
    }
}
