import Foundation

/// Line-oriented, contextual DSL. Shell text is opaque after the action separator.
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
    // Editors also need the source locations of repeated group references.
    static func parse(_ text: String, onLine: ((Int, [String], Bool) -> Void)? = nil) throws -> [KeyNode] {
        let root = Draft(key: "", name: "root", line: 1)
        var context: [Draft] = []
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
        func keyAndRest(_ source: String, line: Int) throws -> (String, String) {
            guard let first = source.first else { throw failure(line, "缺少按键。") }
            let isSpace = source.hasPrefix("<space>")
            let key = isSpace ? " " : String(first)
            guard isSpace || (key == key.lowercased() && key.unicodeScalars.allSatisfy({ (33...126).contains(Int($0.value)) }) && key != "@" && key != "#") else {
                throw failure(line, "按键须为一个小写字母、数字或 ASCII 符号，或 <space>；@ 和 # 为保留符号。")
            }
            let remainder = String(source.dropFirst(isSpace ? 7 : 1))
            guard remainder.isEmpty || remainder.first?.isWhitespace == true else { throw failure(line, "按键后需要空格。") }
            return (key, String(remainder.drop(while: { $0 == " " || $0 == "\t" })))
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
            if content.hasPrefix("@") {
                let depth = content.prefix(while: { $0 == "@" }).count
                let rest = trim(String(content.dropFirst(depth)))
                if depth == 1 && rest.isEmpty {
                    context = []
                    onLine?(index, [], false)
                    continue
                }
                guard depth <= context.count + 1 else { throw failure(line, "分组层级不能跳级；缺少第 \(depth - 1) 层上下文。") }
                let (key, suffix) = try keyAndRest(rest, line: line)
                let parent = depth == 1 ? root : context[depth - 2]
                let name: String?
                if suffix.isEmpty { name = nil }
                else {
                    guard suffix.hasPrefix("- ") else { throw failure(line, "分组格式：@ 按键 - 名称；切回已有分组可写 @ 按键。") }
                    let value = trim(String(suffix.dropFirst(2)))
                    guard !value.isEmpty else { throw failure(line, "分组名称不能为空。") }
                    name = value
                }
                let group: Draft
                if let existing = parent.children.first(where: { $0.key == key }) {
                    guard existing.script == nil else { throw failure(line, "按键 \(key == " " ? "<space>" : key) 已被动作占用。") }
                    guard name == nil || name == existing.name else { throw failure(line, "同级分组按键 \(key == " " ? "<space>" : key) 已定义为“\(existing.name)”。") }
                    group = existing
                } else {
                    guard let name else { throw failure(line, "分组 \(key == " " ? "<space>" : key) 尚未声明，请先写名称。") }
                    group = Draft(key: key, name: name, line: line)
                    parent.children.append(group)
                }
                context = Array(context.prefix(depth - 1)) + [group]
                onLine?(index, context.map(\.key), name != nil)
                continue
            }
            let (key, suffix) = try keyAndRest(String(content), line: line)
            guard suffix.hasPrefix("- "), let separator = suffix.dropFirst(2).firstIndex(of: ":") else { throw failure(line, "动作格式：按键 - 名称 : shell 脚本。") }
            let name = trim(String(suffix[suffix.index(suffix.startIndex, offsetBy: 2)..<separator]))
            // Remove only one optional formatting space. Preserve all shell quotes, #, URLs,
            // colons, backslashes and trailing spaces. Never tokenize or execute on load.
            var script = String(suffix[suffix.index(after: separator)...])
            if script.first == " " { script.removeFirst() }
            guard !name.isEmpty, !trim(script).isEmpty else { throw failure(line, "动作名称和脚本不能为空。") }
            let parent = context.last ?? root
            guard !parent.children.contains(where: { $0.key == key }) else { throw failure(line, "当前分组的按键 \(key == " " ? "<space>" : key) 重复。") }
            parent.children.append(Draft(key: key, name: name, line: line, script: script))
            onLine?(index, context.map(\.key) + [key], true)
        }
        func freeze(_ node: Draft, prefix: [String]) throws -> KeyNode {
            let path = prefix + [node.key]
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
