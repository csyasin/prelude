import AppKit
import SwiftUI
import PreludeCore

struct SymbolChooser: View {
    @SwiftUI.Binding var item: SequenceEntry
    let parentPath: [String]
    @State private var query = ""
    @State private var hex = ""
    private static let palette = ["FF5F57", "FF9500", "FFCC00", "30D158", "00C7BE", "32ADE6", "007AFF", "AF52DE", "FF2D55"]

    private var results: [String] {
        let id = query.trimmingCharacters(in: .whitespaces).lowercased()
        if id.isEmpty { return SystemSymbolCatalog.names }
        var matches = SystemSymbolCatalog.names.filter { $0.contains(id) }
        if NSImage(systemSymbolName: id, accessibilityDescription: nil) != nil {
            matches.removeAll { $0 == id }
            matches.insert(id, at: 0)
        }
        return matches
    }

    private var resetLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.counterclockwise").imageScale(.small)
            Text("重置")
        }
        .fixedSize()
    }

    var body: some View {
        let matches = results
        let tint = item.iconTint(parentPath: parentPath)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(SystemSymbolCatalog.names.isEmpty ? "输入完整符号名" : "搜索符号", text: $query)
                        .textFieldStyle(.plain)
                        .onSubmit { if let first = matches.first { item.symbol = first } }
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain).accessibilityLabel("清空搜索")
                    }
                }.padding(10).background(.quaternary.opacity(0.55), in: Capsule())
                Button { item.symbol = ""; query = "" } label: { resetLabel }
                    .disabled(item.symbol.isEmpty)
                    .accessibilityLabel("重置图标")
                    .help("恢复默认图标")
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 5), count: 8), spacing: 5) {
                    ForEach(matches, id: \.self) { symbol in
                        Button { item.symbol = symbol } label: {
                            if item.symbol == symbol {
                                ShortcutIcon(icon: .symbol(symbol), tint: tint, size: 36)
                            } else {
                                Image(systemName: symbol)
                                    .font(.system(size: 16))
                                    .frame(width: 36, height: 36)
                                    .contentShape(Rectangle())
                            }
                        }
                        .buttonStyle(.plain).help(symbol).accessibilityLabel(symbol)
                    }
                }
            }
            .id(query)
            .frame(height: 210)
            .overlay { if matches.isEmpty { Text("没有匹配的符号").foregroundStyle(.secondary) } }
            Divider()
            HStack {
                Text("图标颜色").font(.headline)
                Spacer()
                Text("#").foregroundStyle(.secondary)
                TextField("RRGGBB", text: $hex)
                    .accessibilityLabel("十六进制颜色")
                    .textFieldStyle(.plain).font(.system(.body, design: .monospaced))
                    .frame(width: 64)
                    .onChange(of: hex) { _, value in
                        let digits = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                        if digits.isEmpty { item.color = "" }
                        if digits.count == 6 && digits.allSatisfy({ $0.isHexDigit && $0.isASCII }) {
                            item.color = digits.uppercased()
                        }
                    }
                    .onSubmit {
                        let value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                        if value.count == 3 && value.allSatisfy({ $0.isHexDigit && $0.isASCII }) {
                            item.color = value.map { "\($0)\($0)" }.joined().uppercased()
                        }
                        hex = item.color
                    }
                Button { item.color = ""; hex = "" } label: { resetLabel }
                    .disabled(item.color.isEmpty && hex.isEmpty)
                    .accessibilityLabel("重置颜色")
                    .help("恢复默认颜色")
            }
            HStack {
                ForEach(Self.palette, id: \.self) { value in
                    Button { item.color = value; hex = value } label: {
                        Circle().fill(Color(iconHex: value)).frame(width: 23, height: 23)
                            .overlay { if item.color == value { Image(systemName: "checkmark").bold().foregroundStyle(.white) } }
                    }
                    .buttonStyle(.plain).accessibilityLabel("#" + value)
                    if value != Self.palette.last { Spacer(minLength: 0) }
                }
            }
        }
        .buttonStyle(.borderless)
        .onAppear { hex = item.color }
        .frame(width: 340).padding(18)
    }
}
