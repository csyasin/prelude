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

    public var keyLabel: String { key.isEmpty ? "?" : SequenceKey.display(key) }
    public var keyAccessibilityLabel: String { key.isEmpty ? "未设置" : SequenceKey.accessibilityLabel(key) }
    fileprivate var keyToken: String { SequenceKey.token(key) }

    fileprivate var declaration: String {
        var title = name.trimmingCharacters(in: .whitespaces)
        let style = [symbol, color.isEmpty ? "" : "#" + color].filter { !$0.isEmpty }
        if !style.isEmpty { title += " [\(style.joined(separator: " "))]" }
        return "\(keyToken) \(title)" + (isGroup ? "" : " : " + script)
    }
}

/// A working copy. Stable identities let the editor change a group's key without
/// losing its children, selection or associated comments.
public struct SequenceDocument {
    public var entries: [SequenceEntry] = []
    private struct SourceLine {
        let index: Int
        let id: UUID
        let declaration: String
    }
    private var source: [SourceLine] = []
    private var indentUnit = PreludeRC.defaultIndent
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

        var locations: [[String]: Int] = [:]
        let nodes = try PreludeRC.parse(text) { index, path in locations[path] = index }
        var declarations: [SourceLine] = []
        func makeEntry(_ node: KeyNode) -> SequenceEntry {
            var entry = SequenceEntry(isGroup: node.binding == nil)
            entry.key = node.key
            entry.name = node.label
            entry.script = node.binding?.action ?? ""
            entry.symbol = node.iconName ?? ""
            entry.color = node.colorHex ?? ""
            if let index = locations[node.path] {
                declarations.append(SourceLine(index: index, id: entry.id, declaration: entry.declaration))
            }
            entry.children = node.children.map(makeEntry)
            return entry
        }
        entries = nodes.map(makeEntry)
        source = declarations
        if source.contains(where: { lines[$0.index].first == "\t" }) { indentUnit = "\t" }
    }

    public func serialized() throws -> String {
        func validate(_ siblings: [SequenceEntry], path: [String]) throws {
            var keys = Set<String>()
            for item in siblings {
                let key = item.key
                let label = item.name.trimmingCharacters(in: .whitespaces)
                let location = (path + [label.isEmpty ? "未命名" : label]).joined(separator: " › ")
                func error(_ message: String) -> ConfigError { ConfigError("\(location)：\(message)") }
                guard SequenceKey.isValid(key) else { throw error("请输入单个按键，# 为保留符号。") }
                guard keys.insert(key).inserted else { throw error("同级按键 \(item.keyToken) 已被占用。") }
                guard !label.isEmpty else { throw error("请输入名称。") }
                guard ![item.name, item.script, item.symbol, item.color].contains(where: { $0.contains(where: \.isNewline) }) else {
                    throw error("配置只支持单行文本，多个命令可用 && 连接。")
                }
                guard !label.contains(":") else { throw error("名称不能包含英文冒号。") }
                if item.isGroup {
                    guard !item.children.isEmpty else { throw error("请添加子项。") }
                } else {
                    guard !item.script.trimmingCharacters(in: .whitespaces).isEmpty else { throw error("请输入脚本。") }
                    guard item.children.isEmpty else { throw error("请先移出分组内的子项。") }
                }
                try validate(item.children, path: path + [label])
            }
        }
        try validate(entries, path: [])
        let text = bom + rebuiltLines().joined(separator: newline)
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
        var output = Array(lines.prefix(source.first?.index ?? lines.count))
        if source.isEmpty, output.last == "" { output.removeLast() }
        var notes: [UUID: [String]] = [:]
        var declarations: [UUID: SourceLine] = [:]
        var cursor = output.count
        for line in source {
            notes[line.id] = Array(lines[cursor..<line.index])
            declarations[line.id] = line
            cursor = line.index + 1
        }

        func append(_ items: [SequenceEntry], indent: String) {
            for item in items {
                output += notes.removeValue(forKey: item.id) ?? []
                let declaration = item.declaration
                if let old = declarations[item.id], old.declaration == declaration {
                    let raw = lines[old.index].drop(while: { $0 == " " || $0 == "\t" })
                    output.append(indent + raw)
                } else {
                    output.append(indent + declaration)
                }
                if item.isGroup { append(item.children, indent: indent + indentUnit) }
            }
        }
        append(entries, indent: "")
        for line in source {
            if let orphaned = notes[line.id] {
                output += orphaned.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            }
        }
        output += source.isEmpty ? [""] : Array(lines[cursor...])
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
