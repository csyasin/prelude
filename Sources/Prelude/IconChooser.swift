import AppKit
import SwiftUI
import PreludeCore

/// The popover owns its draft. Only an explicit confirmation changes the document.
struct SequenceDetailsEditor: View {
    @State var draft: SequenceEntry
    @AppStorage("Prelude.recentIcons") private var recentIcons = ""
    let parentPath: [String]
    let iconResolver: IslandIcon.Resolver
    let onSave: (SequenceEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    private static let palette = ["FF5F57", "FF9500", "FFCC00", "30D158", "00C7BE", "32ADE6", "007AFF", "AF52DE", "FF2D55"]

    private var normalizedColor: String? {
        let digits = draft.color.trimmingCharacters(in: .whitespaces)
        if digits.isEmpty { return "" }
        guard digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        switch digits.count {
        case 3: return digits.map { "\($0)\($0)" }.joined().uppercased()
        case 6: return digits.uppercased()
        default: return nil
        }
    }

    private var preview: SequenceEntry {
        var entry = draft
        entry.name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.color = normalizedColor ?? ""
        return entry
    }

    private var validationError: String? {
        if preview.name.isEmpty { return "请输入名称" }
        if draft.name.contains(":") || draft.name.contains(where: \.isNewline) {
            return "名称不能含英文冒号或换行"
        }
        if !draft.iconName.isEmpty && !HugeIcons.contains(draft.iconName) {
            return "图标不存在，请重新选择或重置"
        }
        if normalizedColor == nil { return "请输入 3 或 6 位十六进制颜色" }
        return nil
    }

    private var recent: [String] {
        recentIcons.split(separator: " ").map(String.init).filter(HugeIcons.contains)
    }

    private func save() {
        guard validationError == nil else { return }
        let entry = preview
        if !entry.iconName.isEmpty {
            let updated = [entry.iconName] + recent.filter { $0 != entry.iconName }
            recentIcons = updated.prefix(8).joined(separator: " ")
        }
        dismiss()
        onSave(entry)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                SequenceGlyph(item: preview, parentPath: parentPath, resolver: iconResolver, size: 36)
                TextField(draft.isGroup ? "分组名称" : "指令名称", text: $draft.name)
                    .accessibilityLabel("名称")
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                    .focused($nameFocused)
                    .onSubmit(save)
            }
            IconChooser(selection: $draft.iconName, recent: recent, tint: preview.iconTint(parentPath: parentPath))
            Divider()
            colors
            HStack(spacing: 8) {
                if let error = validationError {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("完成", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(validationError != nil)
            }
            .buttonStyle(.bordered)
        }
        .foregroundStyle(.primary)
        .buttonStyle(.borderless)
        .frame(width: 340).padding(18)
        .onAppear { nameFocused = true }
    }

    @ViewBuilder private var colors: some View {
        HStack {
            Text("图标颜色").font(.headline)
            Spacer()
            Text("#").foregroundStyle(.secondary)
            TextField("RRGGBB", text: $draft.color)
                .accessibilityLabel("十六进制颜色")
                .textFieldStyle(.plain).font(.system(.body, design: .monospaced))
                .frame(width: 64)
                .onChange(of: draft.color) { _, value in
                    if value.hasPrefix("#") { draft.color = String(value.dropFirst()) }
                }
                .onSubmit { if let color = normalizedColor { draft.color = color } }
            Button { draft.color = "" } label: { ResetLabel() }
                .disabled(draft.color.isEmpty)
                .accessibilityLabel("重置颜色")
                .help("恢复默认颜色")
        }
        HStack {
            ForEach(Self.palette, id: \.self) { value in
                Button { draft.color = value } label: {
                    Circle().fill(Color(iconHex: value)).frame(width: 23, height: 23)
                        .overlay { if normalizedColor == value { HugeIcon("tick-02", size: 16).foregroundStyle(.white) } }
                }
                .buttonStyle(.plain).accessibilityLabel("#" + value)
                if value != Self.palette.last { Spacer(minLength: 0) }
            }
        }
    }
}

private struct IconChooser: View {
    @SwiftUI.Binding var selection: String
    let recent: [String]
    let tint: IconTint
    @State private var query = ""
    @State private var matches = HugeIcons.names

    var body: some View {
        HStack {
            HStack {
                HugeIcon("search-01").foregroundStyle(.secondary)
                TextField("搜索英文图标名", text: $query)
                    .textFieldStyle(.plain)
                    .onChange(of: query) { _, value in matches = HugeIcons.search(value) }
                    .onSubmit {
                        if !query.isEmpty, let first = matches.first { selection = first }
                    }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        HugeIcon("cancel-circle").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).accessibilityLabel("清空搜索")
                }
            }.padding(10).background(.quaternary.opacity(0.55), in: Capsule())
            Button { selection = ""; query = "" } label: { ResetLabel() }
                .disabled(selection.isEmpty)
                .accessibilityLabel("重置图标")
                .help("恢复默认图标")
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if query.isEmpty && !recent.isEmpty {
                    Text("最近使用").font(.caption).foregroundStyle(.secondary)
                    grid(recent)
                    Text("全部图标").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                }
                grid(matches)
            }
        }
        .id(query)
        .frame(height: 210)
        .overlay { if matches.isEmpty { Text("没有匹配的图标").foregroundStyle(.secondary) } }
    }

    private func grid(_ names: [String]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 5), count: 8), spacing: 5) {
            ForEach(names, id: \.self) { name in
                Button { selection = name } label: {
                    if selection == name {
                        ShortcutIcon(icon: .huge(name), tint: tint, size: 36, glyphSize: 22)
                    } else {
                        HugeIcon(name, size: 22)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain).help(name).accessibilityLabel(name)
            }
        }
    }
}

private struct ResetLabel: View {
    var body: some View {
        HStack(spacing: 4) {
            HugeIcon("undo-02", size: 15)
            Text("重置")
        }
        .fixedSize()
    }
}
