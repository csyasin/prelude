import AppKit
import SwiftUI
import PreludeCore

struct SequenceInspector: View {
    @SwiftUI.Binding var item: SequenceEntry
    let ancestors: [SequenceEntry]
    let iconResolver: IslandIcon.Resolver
    let runner: ActionRunner?
    let open: (UUID?) -> Void
    let remove: () -> Void
    @State private var choosingIcon = false
    @State private var recording = false
    @State private var invalidKey = false
    @State private var confirmingGroup = false
    @FocusState private var keyFocused: Bool
    @FocusState private var editingName: Bool

    var body: some View {
        content
            .task {
                guard item.name.isEmpty else { return }
                await Task.yield()
                editingName = true
            }
            .alert("将指令转为分组？", isPresented: $confirmingGroup) {
                Button("取消", role: .cancel) {}
                Button("转为分组") {
                    item.convertToGroup()
                }
            } message: {
                Text("原指令会保留为第一个子项，需连续按两次 \(item.keyLabel) 才能触发。")
            }
    }

    private var parentPath: [String] { ancestors.map(\.key) }

    private var content: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 14) {
                Button { choosingIcon = true } label: {
                    SequenceGlyph(item: item, parentPath: parentPath, resolver: iconResolver, size: 58)
                }
                .buttonStyle(.plain).help("选择 SF Symbol 和颜色")
                .accessibilityLabel("选择图标和颜色")
                .popover(isPresented: $choosingIcon) { SymbolChooser(item: $item, parentPath: parentPath) }
                HStack(spacing: 8) {
                    Image(systemName: SequenceGlyph.defaultSymbol(isGroup: item.isGroup))
                        .symbolRenderingMode(.monochrome)
                        .fixedSize()
                        .accessibilityLabel(item.isGroup ? "分组" : "指令")
                        .help(item.isGroup ? "分组" : "指令")
                    TextField("输入名称", text: $item.name)
                        .textFieldStyle(.plain)
                        .focused($editingName).accessibilityLabel("名称")
                }
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .contextMenu {
                    if !item.isGroup {
                        Button("转为分组", systemImage: "folder") {
                            if item.script.isEmpty { item.convertToGroup() }
                            else { confirmingGroup = true }
                        }
                        .labelStyle(.titleAndIcon)
                    } else if item.children.isEmpty {
                        Button("转为指令", systemImage: "terminal") { item.isGroup = false }
                            .labelStyle(.titleAndIcon)
                    }
                }
                Button(action: remove) { Image(systemName: "trash").frame(width: 28, height: 28) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("删除")
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("按键序列").font(.headline)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ancestors) { group in
                                KeycapLabel(label: group.keyLabel).modifier(RoundedKeycap(outlined: true))
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            keyButton.id(item.id)
                        }.padding(2)
                    }
                    .onChange(of: recording, initial: true) { _, _ in
                        proxy.scrollTo(item.id)
                    }
                }
                if invalidKey {
                    Text("请按字母、数字、空格或符号键（# 除外）。")
                        .foregroundStyle(.orange).font(.caption)
                }
            }
            if item.isGroup {
                Button { open(nil) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus").foregroundStyle(Color.accentColor)
                        Text(item.children.isEmpty ? "添加子项" : "编辑子项").font(.headline)
                        Spacer()
                        Text("\(item.children.count) 项").foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .padding(16).contentShape(Rectangle())
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
                if !item.children.isEmpty {
                    childList
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("脚本").font(.headline)
                        Spacer()
                        Button {
                            runner?.run(item.script, label: item.displayName)
                        } label: {
                            Label("点击测试", systemImage: "play.fill")
                                .font(.system(size: 12, weight: .medium)).imageScale(.small)
                        }
                        .buttonStyle(.borderless)
                        .disabled(runner == nil || item.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help(runner == nil ? "预览模式下不执行脚本" : "立即执行输入框中的脚本")
                    }
                    ScriptField(text: $item.script)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(14)
                        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .padding(.horizontal, 6).padding(.top, 8)
    }

    private var childList: some View {
        let edgeHeight: CGFloat = 20
        return ScrollView {
            VStack(spacing: 0) {
                ForEach(item.children) { child in
                    Button { open(child.id) } label: {
                        HStack(spacing: 10) {
                            SequenceGlyph(item: child, parentPath: parentPath + [item.key],
                                          resolver: iconResolver, size: 26)
                            Text(child.displayName).lineLimit(1)
                            Spacer()
                            KeycapLabel(label: child.keyLabel).modifier(RoundedKeycap())
                        }
                        .frame(height: 42).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .sequenceRowBlur(inset: edgeHeight)
                }
            }
            // Keep the first and last rows clear of the blur at rest.
            .padding(.vertical, edgeHeight)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.never)
        .mask { SequenceScrollMask(top: edgeHeight, bottom: edgeHeight) }
        .padding(.top, -edgeHeight)
    }

    private var keyButton: some View {
        Button {
            recording.toggle()
            keyFocused = recording
            invalidKey = false
        } label: {
            KeycapLabel(label: recording ? "请按键…" : item.key.isEmpty ? "录入按键" : item.keyLabel)
                .modifier(RoundedKeycap(highlighted: true, outlined: true))
        }
        .buttonStyle(.plain)
        .help("点击录入按键")
        .focusable().focused($keyFocused).focusEffectDisabled()
        .accessibilityLabel("录入按键").accessibilityValue(item.keyAccessibilityLabel)
        .onChange(of: keyFocused) { _, focused in if !focused { recording = false } }
        .onKeyPress { press in
            guard recording else { return .ignored }
            if press.key == .escape {
                recording = false
                invalidKey = false
                return .handled
            }
            if press.key == .tab {
                recording = false
                invalidKey = false
                return .ignored
            }
            let key = press.characters.lowercased()
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty,
                  SequenceKey.isValid(key) else { invalidKey = true; return .handled }
            item.key = key
            recording = false
            invalidKey = false
            keyFocused = false
            return .handled
        }
    }
}

/// Shell code must never receive rich paste, smart quotes or automatic substitutions.
private struct ScriptField: NSViewRepresentable {
    @SwiftUI.Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.autohidesScrollers = true
        view.drawsBackground = false
        view.isRichText = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.allowsUndo = true
        view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        view.textColor = .labelColor
        view.setAccessibilityLabel("脚本")
        view.delegate = context.coordinator
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
        view.string = text
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: SwiftUI.Binding<String>
        init(text: SwiftUI.Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { text.wrappedValue = view.string }
        }
    }
}
