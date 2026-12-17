import Foundation

public struct SequenceEntry: Identifiable, Equatable {
    public private(set) var id = UUID()
    public var key = ""
    public var name = ""
    public var symbol = ""
    public var color = ""
    public var script = ""
    public var isGroup: Bool
    public var children: [SequenceEntry] = []

    public init(isGroup: Bool = false) { self.isGroup = isGroup }

    public func iconTint(parentPath: [String]) -> IconTint {
        IconTint(path: parentPath + [key], colorHex: color.isEmpty ? nil : color)
    }

    public mutating func convertToGroup() {
        guard !isGroup else { return }
        var child = self
        child.id = UUID()
        children = script.isEmpty ? [] : [child]
        script = ""
        isGroup = true
    }

    fileprivate var keyToken: String { key == " " ? "<space>" : key }

    fileprivate func line(depth: Int, reference: Bool = false) -> String {
        let prefix = isGroup ? String(repeating: "@", count: depth) + " " : ""
        if reference { return prefix + keyToken }
        var title = name.trimmingCharacters(in: .whitespaces)
        let style = [symbol, color.isEmpty ? "" : "#" + color].filter { !$0.isEmpty }
        if !style.isEmpty { title += " [\(style.joined(separator: " "))]" }
        return "\(prefix)\(keyToken) - \(title)" + (isGroup ? "" : " : " + script)
    }
}

/// A working copy. Stable identities let the editor change a group's key without
/// losing its children, selection, comments or references in the source.
public struct SequenceDocument {
    public var entries: [SequenceEntry] = []
    private struct SourceLine {
        let index: Int
        let path: [String]
        let named: Bool
    }
    private var originalEntries: [SequenceEntry] = []
    private var source: [SourceLine] = []
    private var originals: [[String]: SequenceEntry] = [:]
    private let lines: [String]
    private let bom: String
    private let newline: String

    public init(_ text: String) throws {
        bom = text.hasPrefix("\u{FEFF}") ? "\u{FEFF}" : ""
        newline = text.first { $0 == "\r\n" || $0 == "\r" || $0 == "\n" }.map(String.init) ?? "\n"
        lines = String(text.dropFirst(bom.count)).replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        if lines.allSatisfy({ line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty || trimmed.hasPrefix("#")
        }) { return }

        var locations: [SourceLine] = []
        let nodes = try PreludeRC.parse(text) { index, path, named in
            locations.append(SourceLine(index: index, path: path, named: named))
        }
        source = locations
        var byPath: [[String]: SequenceEntry] = [:]
        func makeEntry(_ node: KeyNode) -> SequenceEntry {
            var entry = SequenceEntry(isGroup: node.binding == nil)
            entry.key = node.key
            entry.name = node.label
            entry.script = node.binding?.action ?? ""
            entry.symbol = node.iconName ?? ""
            entry.color = node.colorHex ?? ""
            entry.children = node.children.map(makeEntry)
            byPath[node.path] = entry
            return entry
        }
        entries = nodes.map(makeEntry)
        originalEntries = entries
        originals = byPath
    }

    public func serialized() throws -> String {
        var current: [UUID: SequenceEntry] = [:]
        func validate(_ siblings: [SequenceEntry], path: [String]) throws {
            var keys = Set<String>()
            for item in siblings {
                let key = item.key
                let label = item.name.trimmingCharacters(in: .whitespaces)
                let location = (path + [label.isEmpty ? "未命名" : label]).joined(separator: " › ")
                func error(_ message: String) -> ConfigError { ConfigError("\(location)：\(message)") }
                guard key.utf8.count == 1, let byte = key.utf8.first, (32...126).contains(byte),
                      key == key.lowercased(), key != "@", key != "#" else { throw error("请输入单个按键，@ 和 # 为保留符号。") }
                guard keys.insert(key).inserted else { throw error("同级按键 \(item.keyToken) 已被占用。") }
                guard !label.isEmpty else { throw error("请输入名称。") }
                guard ![item.name, item.script, item.symbol, item.color].contains(where: { $0.contains(where: \.isNewline) }) else {
                    throw error("配置只支持单行文本，多个命令可用 && 连接。")
                }
                if item.isGroup {
                    guard !item.children.isEmpty else { throw error("请添加子项。") }
                } else {
                    guard !label.contains(":") else { throw error("指令名称不能包含英文冒号。") }
                    guard !item.script.trimmingCharacters(in: .whitespaces).isEmpty else { throw error("请输入脚本。") }
                    guard item.children.isEmpty else { throw error("请先移出分组内的子项。") }
                }
                current[item.id] = item
                try validate(item.children, path: path + [label])
            }
        }
        try validate(entries, path: [])
        func sameStructure(_ lhs: [SequenceEntry], _ rhs: [SequenceEntry]) -> Bool {
            lhs.count == rhs.count && zip(lhs, rhs).allSatisfy {
                $0.id == $1.id && $0.isGroup == $1.isGroup && sameStructure($0.children, $1.children)
            }
        }

        var output = lines
        if !sameStructure(entries, originalEntries) {
            output = rebuiltLines()
        } else {
            // Preserve unrelated lines verbatim, including repeated context switches.
            for line in source {
                guard let old = originals[line.path], let item = current[old.id] else { continue }
                let depth = line.path.count
                let updated = item.line(depth: depth, reference: !line.named)
                if updated != old.line(depth: depth, reference: !line.named) {
                    let indent = lines[line.index].prefix { $0 == " " || $0 == "\t" }
                    output[line.index] = String(indent) + updated
                }
            }
        }
        let text = bom + output.joined(separator: newline)
        let parsed = try PreludeRC.parse(text)
        func verify(_ items: [SequenceEntry], _ nodes: [KeyNode]) throws {
            guard items.count == nodes.count else { throw ConfigError("按键层级不一致。") }
            for (item, node) in zip(items, nodes) {
                guard item.key == node.key, item.name.trimmingCharacters(in: .whitespaces) == node.label,
                      item.symbol == (node.iconName ?? ""), item.color.uppercased() == (node.colorHex ?? ""),
                      (item.isGroup ? nil : item.script) == node.binding?.action else {
                    throw ConfigError("“\(item.name)”无法按原样保存，请检查名称末尾的方括号、图标和颜色。")
                }
                try verify(item.children, node.children)
            }
        }
        try verify(entries, parsed)
        return text
    }

    private func rebuiltLines() -> [String] {
        // Keep file-level comments in place and move leading comments with each declaration.
        var output: [String] = []
        var notes: [UUID: [String]] = [:]
        var declarations: [UUID: (raw: String, canonical: String)] = [:]
        var cursor = 0
        var pending: [String] = []
        for line in source {
            pending += lines[cursor..<line.index]
            if cursor == 0 {
                output = pending
                pending = []
            }
            cursor = line.index + 1
            if let item = originals[line.path], line.named, notes[item.id] == nil {
                notes[item.id] = pending
                declarations[item.id] = (lines[line.index], item.line(depth: line.path.count))
                pending = []
            }
        }
        if source.isEmpty { output = lines.last == "" ? Array(lines.dropLast()) : lines }
        let tail = source.isEmpty ? [""] : pending + lines[cursor...]
        func append(_ items: [SequenceEntry], parent: SequenceEntry?, depth: Int) {
            var restore = false
            for item in items {
                if restore && !item.isGroup {
                    output.append(parent?.line(depth: depth - 1, reference: true) ?? "@")
                }
                output += notes.removeValue(forKey: item.id) ?? []
                let line = item.line(depth: depth)
                if let original = declarations[item.id], original.canonical == line {
                    output.append(original.raw)
                } else {
                    output.append(line)
                }
                if item.isGroup { append(item.children, parent: item, depth: depth + 1) }
                restore = item.isGroup
            }
        }
        append(entries, parent: nil, depth: 1)
        for line in source {
            if let id = originals[line.path]?.id, let orphaned = notes.removeValue(forKey: id) {
                output += orphaned.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            }
        }
        output += tail
        return output
    }

    /// Refuse to replace an external edit, including one made during the debounce interval.
    public func save(to url: URL, replacing expected: Data) throws -> Data {
        let data = Data(try serialized().utf8)
        let target = url.resolvingSymlinksInPath()
        guard try Data(contentsOf: target) == expected else {
            throw ConfigError("文件已在外部修改，已暂停同步。")
        }
        if data != expected { try data.write(to: target, options: .atomic) }
        return data
    }
}
