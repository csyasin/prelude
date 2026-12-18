import Foundation

/// Indentation defines the tree. Shell text is opaque after the action separator.
enum PreludeRC {
    private final class Draft {
        let key: String
        let name: String
        let line: Int
        let script: String?
        var children: [Draft] = []
        init(key: String, name: String, line: Int, script: String? = nil) {
            self.key = key; self.name = name; self.line = line; self.script = script
        }
    }
    static let defaultIndent = "    "

    static func parse(_ text: String, onLine: ((Int, [String]) -> Void)? = nil) throws -> [KeyNode] {
        let root = Draft(key: "", name: "root", line: 1)
        var parents = [root]
        var indentUnit: String?
        func failure(_ line: Int, _ message: String) -> ConfigError { ConfigError("第 \(line) 行：\(message)") }
        func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespaces) }
        // Only a space-separated suffix of the title can describe an icon.
        // Never interpret brackets or color literals in the shell command.
        func title(_ node: Draft) throws -> (label: String, icon: String?, color: String?) {
            let name = node.name
            guard name.last == "]", let start = name.lastIndex(of: "["),
                  start == name.startIndex || name[name.index(before: start)].isWhitespace else {
                return (name, nil, nil)
            }
            let label = trim(String(name[..<start]))
            guard !label.isEmpty else { throw failure(node.line, "图标配置前需要填写名称。") }
            var parts = name[start...].dropFirst().dropLast().split(whereSeparator: \.isWhitespace)
            guard !parts.isEmpty else { throw failure(node.line, "方括号内需要填写图标或颜色。") }
            var color: String?
            if let last = parts.last, last.first == "#" {
                let digits = last.dropFirst()
                guard [3, 6].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
                    throw failure(node.line, "颜色格式为 #RGB 或 #RRGGBB。")
                }
                color = (digits.count == 3 ? digits.map { "\($0)\($0)" }.joined() : String(digits)).uppercased()
                parts.removeLast()
            }
            guard parts.count <= 1, parts.first?.contains("#") != true else {
                throw failure(node.line, "图标配置格式为 [图标名 #RRGGBB]，图标和颜色可单独填写。")
            }
            return (label, parts.first.map(String.init), color)
        }
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for (index, raw) in normalized.components(separatedBy: "\n").enumerated() {
            let line = index + 1
            let source = index == 0 && raw.hasPrefix("\u{FEFF}") ? String(raw.dropFirst()) : raw
            let content = source.drop(while: { $0 == " " || $0 == "\t" })
            if content.isEmpty || content.hasPrefix("#") { continue }
            if content.hasPrefix("!leader") {
                throw failure(line, "激活快捷键请在 Prelude 偏好设置中管理；preluderc 只配置按键序列。")
            }
            let indent = source[..<content.startIndex]
            if !indent.isEmpty {
                let unit = indent.first == "\t" ? "\t" : defaultIndent
                guard (indentUnit == nil || indentUnit == unit),
                      indent.allSatisfy({ $0 == indent.first }),
                      indent.count.isMultiple(of: unit.count) else {
                    throw failure(line, "每级缩进 4 个空格或 1 个 Tab，全文请统一使用一种方式。")
                }
                indentUnit = unit
            }
            let depth = indent.count / (indentUnit ?? defaultIndent).count
            guard depth < parents.count else {
                throw failure(line, "缩进不能跳级，只有分组下可以添加子项。")
            }
            parents.removeSubrange((depth + 1)...)
            let parent = parents[depth]
            let token = content.prefix { $0 != " " && $0 != "\t" }
            guard let key = SequenceKey.parse(String(token)) else {
                throw failure(line, "按键须为单个小写字母、数字、ASCII 符号（# 除外）或 <space>。按键后需要空格。")
            }
            let suffix = String(content[token.endIndex...].drop(while: { $0 == " " || $0 == "\t" }))
            guard !suffix.hasPrefix("- ") else {
                throw failure(line, "按键和名称之间只需空格，请移除旧的分隔符 -。")
            }
            guard !parent.children.contains(where: { $0.key == key }) else {
                throw failure(line, "同级按键 \(token) 重复。")
            }

            // Split after the key so ':' itself can still be bound. Only consume
            // one formatting space after the delimiter; shell text is opaque.
            let separator = suffix.firstIndex(of: ":")
            let name = trim(String(suffix[..<(separator ?? suffix.endIndex)]))
            guard !name.isEmpty else { throw failure(line, "请填写分组或指令名称。") }
            var script: String?
            if let separator {
                var action = suffix[suffix.index(after: separator)...]
                if action.first == " " { action = action.dropFirst() }
                guard !trim(String(action)).isEmpty else { throw failure(line, "冒号后需要填写脚本。") }
                script = String(action)
            }
            let node = Draft(key: key, name: name, line: line, script: script)
            parent.children.append(node)
            if script == nil { parents.append(node) }
        }
        func freeze(_ node: Draft, prefix: [String]) throws -> KeyNode {
            let path = prefix + [node.key]
            onLine?(node.line - 1, path)
            let display = try title(node)
            let binding = node.script.map { Binding(sequence: path, label: display.label, action: $0) }
            guard binding != nil || !node.children.isEmpty else { throw failure(node.line, "分组“\(display.label)”没有动作。") }
            return KeyNode(path: path, label: display.label, binding: binding,
                           children: try node.children.map { try freeze($0, prefix: path) },
                           iconName: display.icon, colorHex: display.color)
        }
        guard !root.children.isEmpty else { throw failure(1, "至少需要一个动作。") }
        return try root.children.map { try freeze($0, prefix: []) }
    }
}
