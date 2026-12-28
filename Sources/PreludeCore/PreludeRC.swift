import Foundation

/// A single source representation feeds both the launcher and the editor.
/// Only the editor needs to re-emit the original BOM, line endings and comments.
struct PreludeRC {
    static let defaultIndent = "    "
    let lines: [String]
    let bom: String
    let newline: String

    init(_ text: String) {
        bom = text.hasPrefix("\u{FEFF}") ? "\u{FEFF}" : ""
        let body = bom.isEmpty ? text : String(text.dropFirst())
        if body.utf8.contains(13) {
            newline = body.first { $0 == "\r\n" || $0 == "\r" || $0 == "\n" }.map(String.init) ?? "\n"
            lines = body.replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        } else {
            newline = "\n"
            lines = body.components(separatedBy: "\n")
        }
    }

    func parse() throws -> [KeyNode] {
        let root = Draft(key: "", name: "", line: 1)
        var parents = [root]
        var indentation = Indentation()
        for (index, raw) in lines.enumerated() {
            let line = index + 1
            let content = raw.drop(while: isSeparator)
            if content.isEmpty || content.hasPrefix("#") { continue }
            if content.hasPrefix("!leader") {
                throw failure(line, "激活快捷键请在 Prelude 偏好设置中管理；preluderc 只配置按键序列。")
            }

            let depth = try indentation.depth(of: raw[..<content.startIndex], line: line)
            guard depth < parents.count else {
                throw failure(line, "缩进不能跳级，只有分组下可以添加子项。")
            }
            parents.removeSubrange((depth + 1)...)
            let node = try parents[depth].addChild(content, line: line)
            if node.script == nil { parents.append(node) }
        }
        guard !root.children.isEmpty else { throw failure(1, "至少需要一个动作。") }
        return try root.children.map { try $0.freeze(prefix: []) }
    }

    private struct Indentation {
        private var unit: String?

        mutating func depth(of indent: Substring, line: Int) throws -> Int {
            guard let first = indent.first else { return 0 }
            let expected = first == "\t" ? "\t" : defaultIndent
            guard unit == nil || unit == expected,
                  indent.allSatisfy({ $0 == first }),
                  indent.count.isMultiple(of: expected.count) else {
                throw failure(line, "每级缩进 4 个空格或 1 个 Tab，全文请统一使用一种方式。")
            }
            unit = expected
            return indent.count / expected.count
        }
    }

    /// The parent stack contains only groups. Finish the structure before
    /// validating titles, so diagnostics retain their original precedence.
    private final class Draft {
        let key: String
        let name: String
        let line: Int
        let script: String?
        private var keys = Set<String>()
        private(set) var children: [Draft] = []

        init(key: String, name: String, line: Int, script: String? = nil) {
            self.key = key
            self.name = name
            self.line = line
            self.script = script
        }

        func addChild(_ content: Substring, line: Int) throws -> Draft {
            let token = content.prefix { !isSeparator($0) }
            guard let key = SequenceKey.parse(String(token)) else {
                throw failure(line, "按键须为单个小写字母、数字、ASCII 符号（# 除外）或 <space>。按键后需要空格。")
            }
            let suffix = content[token.endIndex...].drop(while: isSeparator)
            guard !suffix.hasPrefix("- ") else {
                throw failure(line, "按键和名称之间只需空格，请移除旧的分隔符 -。")
            }
            guard keys.insert(key).inserted else { throw failure(line, "同级按键 \(token) 重复。") }

            // ':' itself can be a key. Consume only one formatting space after
            // the delimiter and leave all remaining shell text untouched.
            let separator = suffix.firstIndex(of: ":")
            let name = suffix[..<(separator ?? suffix.endIndex)].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { throw failure(line, "请填写分组或指令名称。") }
            var script: String?
            if let separator {
                var action = suffix[suffix.index(after: separator)...]
                if action.first == " " { action = action.dropFirst() }
                guard !action.trimmingCharacters(in: .whitespaces).isEmpty else {
                    throw failure(line, "冒号后需要填写脚本。")
                }
                script = String(action)
            }
            let node = Draft(key: key, name: name, line: line, script: script)
            children.append(node)
            return node
        }

        func freeze(prefix: [String]) throws -> KeyNode {
            let path = prefix + [key]
            let display = try title()
            let binding = script.map { Binding(sequence: path, label: display.label, action: $0) }
            guard binding != nil || !children.isEmpty else {
                throw failure(line, "分组“\(display.label)”没有动作。")
            }
            return KeyNode(sourceIndex: line - 1, path: path, label: display.label, binding: binding,
                           children: try children.map { try $0.freeze(prefix: path) },
                           iconName: display.icon, colorHex: display.color)
        }

        private func title() throws -> (label: String, icon: String?, color: String?) {
            guard name.last == "]", let start = name.lastIndex(of: "["),
                  start == name.startIndex || name[name.index(before: start)].isWhitespace else {
                return (name, nil, nil)
            }
            let label = name[..<start].trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty else { throw failure(line, "图标配置前需要填写名称。") }
            var parts = name[start...].dropFirst().dropLast().split(whereSeparator: \.isWhitespace)
            guard !parts.isEmpty else { throw failure(line, "方括号内需要填写图标或颜色。") }
            var color: String?
            if let last = parts.last, last.first == "#" {
                guard let hex = IconTint.normalizedHex(last.dropFirst()) else {
                    throw failure(line, "颜色格式为 #RGB 或 #RRGGBB。")
                }
                color = hex
                parts.removeLast()
            }
            guard parts.count <= 1, parts.first?.contains("#") != true else {
                throw failure(line, "图标配置格式为 [图标名 #RRGGBB]，图标和颜色可单独填写。")
            }
            return (label, parts.first.map(String.init), color)
        }
    }
}

private func isSeparator(_ character: Character) -> Bool { character == " " || character == "\t" }
private func failure(_ line: Int, _ message: String) -> ConfigError { ConfigError("第 \(line) 行：\(message)") }
