import AppKit
import SwiftUI
import PreludeCore

struct SequenceEditorView: View {
    @ObservedObject var editor: SequenceEditor
    @ObservedObject var model: AppModel
    @State private var creating: SequenceEntry?
    @State private var deleting: SequenceEntry?
    @State private var discard = false
    @State private var panelHeight: CGFloat = 0
    @State private var topFade: Double = 1
    @GestureState private var drag: (id: UUID, distance: CGFloat)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let rowHeight: CGFloat = 52
    private let sideInset: CGFloat = 24

    var body: some View {
        VStack(spacing: 12) {
            if editor.loaded {
                browser
            } else {
                ContentUnavailableView {
                    Label { Text("配置暂不可用") } icon: { HugeIcon("file-unknown", size: 40) }
                } description: {
                    Text(editor.problem ?? "正在读取配置文件")
                }
                footer.padding(.horizontal, sideInset).padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: model.lastContent, initial: true) { _, _ in editor.sync(model) }
        .onDisappear { editor.save() }
        .alert("删除“\(deleting?.displayName ?? "")”？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { item in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { editor.delete(item) }
        } message: { item in
            Text(item.isGroup ? "分组内的所有按键也会被删除。" : "这条指令会从配置文件中移除。")
        }
        .alert("放弃未保存的修改？", isPresented: $discard) {
            Button("取消", role: .cancel) {}
            Button("重新载入", role: .destructive) { editor.sync(model, discard: true) }
        } message: { Text("将使用磁盘上的配置替换当前草稿。") }
    }

    private var levelAnimation: Animation? {
        reduceMotion || editor.navigationDirection == nil ? nil : .easeOut(duration: 0.18)
    }

    private func levelTransition(distance: CGFloat) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        let shift = editor.navigationDirection == .back ? -distance : distance
        return MenuLevelTransition.transition(offset: shift)
    }

    private var navigation: some View {
        let path = editor.ancestors
        return HStack(alignment: .top, spacing: 10) {
            if path.isEmpty {
                Text("Leader")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(height: 34)
                    .fixedSize()
            } else {
                breadcrumb("Leader", depth: 0).fixedSize()
            }
            ZStack(alignment: .leading) {
                if let group = path.last {
                    HStack(alignment: .top, spacing: 10) {
                        let parents = Array(path.dropLast())
                        if !parents.isEmpty {
                            parentBreadcrumbs(parents)
                                // Leave room for the current group and its key recorder.
                                .frame(maxWidth: 164, alignment: .leading)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        separator
                        entryRow(group, currentGroup: true)
                    }
                    .id(group.id)
                    .transition(levelTransition(distance: 8))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(levelAnimation, value: path.count)
            HugeIcon("plus", size: 19)
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
                .overlay { AddMenu(creating: $creating) }
                .modifier(CircleButtonGlass())
                .popover(item: $creating) { entry in
                    SequenceDetailsEditor(draft: entry, parentPath: path.map(\.key),
                                          iconResolver: model.iconResolver, onSave: editor.add)
                }
        }
        .buttonStyle(.plain)
    }

    // A borderless SwiftUI Menu only tracks clicks within its text line.
    // Use a native pull-down sized to the glass circle, including its edges.
    private struct AddMenu: NSViewRepresentable {
        @SwiftUI.Binding var creating: SequenceEntry?

        func makeNSView(context: Context) -> NSPopUpButton {
            let button = NSPopUpButton(frame: .zero, pullsDown: true)
            button.isBordered = false
            (button.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
            button.setAccessibilityLabel("添加")
            button.toolTip = "添加指令或分组"
            button.addItem(withTitle: "") // A pull-down reserves the first item for its face.
            for (title, isGroup) in [("新建指令", false), ("新建分组", true)] {
                button.addItem(withTitle: title)
                let icon = SequenceGlyph.defaultIcon(isGroup: isGroup)
                button.lastItem?.image = HugeIcon.menuImage(icon)
                #if compiler(>=6.4)
                if #available(macOS 27.0, *) {
                    button.lastItem?.preferredImageVisibility = .visible
                }
                #endif
            }
            button.target = context.coordinator
            button.action = #selector(Coordinator.add(_:))
            return button
        }

        func updateNSView(_ button: NSPopUpButton, context: Context) {
            context.coordinator.creating = $creating
        }

        func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions()
        }

        func makeCoordinator() -> Coordinator { Coordinator(creating: $creating) }

        @MainActor final class Coordinator: NSObject {
            var creating: SwiftUI.Binding<SequenceEntry?>
            init(creating: SwiftUI.Binding<SequenceEntry?>) { self.creating = creating }
            @objc func add(_ button: NSPopUpButton) {
                creating.wrappedValue = SequenceEntry(isGroup: button.indexOfSelectedItem == 2)
            }
        }
    }

    private struct CircleButtonGlass: ViewModifier {
        @ViewBuilder func body(content: Content) -> some View {
            if #available(macOS 26.0, *) {
                content.glassEffect(.regular.interactive(), in: Circle())
            } else {
                content.background(.regularMaterial, in: Circle())
            }
        }
    }

    private var separator: some View {
        HugeIcon("chevron-right", size: 13)
            .foregroundStyle(.tertiary).frame(height: 34).accessibilityHidden(true)
    }

    private func breadcrumb(_ title: String, depth: Int) -> some View {
        Button { editor.back(to: depth) } label: {
            Text(verbatim: title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle)
                .frame(height: 34)
                .contentShape(Rectangle())
        }
        .help("返回\(title)")
    }

    private func parentBreadcrumbs(_ parents: [SequenceEntry]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(parents.enumerated()), id: \.element.id) { index, parent in
                    separator
                    breadcrumb(parent.displayName, depth: index + 1)
                }
            }
            .fixedSize()
            HStack(spacing: 10) {
                if parents.count > 1 {
                    separator
                    Menu {
                        ForEach(Array(parents.dropLast().enumerated()), id: \.element.id) { index, parent in
                            Button(parent.displayName) { editor.back(to: index + 1) }
                        }
                    } label: {
                        HugeIcon("more-horizontal").frame(width: 24, height: 30)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("上级分组")
                    .help("显示折叠的上级分组")
                }
                if let parent = parents.last {
                    separator
                    breadcrumb(parent.displayName, depth: parents.count)
                }
            }
        }
    }

    // Handle clicks behind the controls so row actions and drags never deselect a command.
    private var blankArea: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { editor.selection = nil }
            .allowsHitTesting(selectedCommand != nil)
            .accessibilityHidden(true)
    }

    private var list: some View {
        let items = editor.items
        let selection = editor.selection
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                        row(entry)
                            .offset(y: displacement(index))
                            .zIndex(entry.id == drag?.id ? 1 : 0)
                            .id(entry.id)
                    }
                }
                .padding(.horizontal, sideInset)
                .frame(maxWidth: .infinity)
                // Cover the unused part of a short list as well as the side margins.
                .containerRelativeFrame(.vertical, alignment: .top) { height, _ in
                    max(height, CGFloat(items.count) * rowHeight)
                }
                .background { blankArea }
            }
            .scrollBounceBehavior(.basedOnSize)
            .contentMargins(.bottom, 8, for: .scrollContent)
            .overlay {
                if items.isEmpty {
                    Button("添加第一条指令") { creating = SequenceEntry() }
                        .fixedSize()
                }
            }
            .onChange(of: selection, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: panelHeight) { old, new in
                if new > old, let selection { proxy.scrollTo(selection) }
            }
        }
    }

    private var browser: some View {
        // Give each level its own scroll position without recreating either bar.
        ZStack {
            list
                .id(editor.path)
                .transition(levelTransition(distance: 14))
        }
        .animation(levelAnimation, value: editor.path.count)
        .sequenceBars(rowHeight: rowHeight, topFade: $topFade) {
            VStack(spacing: 0) {
                navigation
                    .padding(.horizontal, sideInset)
                    .padding(.bottom, 12)
                    .background { blankArea }
                    .background(.background)
                // Fade only in the gap so scrolled text never shows through the breadcrumb.
                Rectangle().fill(.background).frame(height: 12)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                    .opacity(topFade)
                    .allowsHitTesting(false)
            }
        } inspector: {
            bottomPanel
                .padding(.horizontal, sideInset)
                .background { blankArea }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
        }
    }

    private var selectedCommand: SequenceEntry? {
        guard let item = editor.selected, !item.isGroup else { return nil }
        return item
    }

    private var bottomPanel: some View {
        let command = selectedCommand
        return VStack(spacing: 0) {
            if let item = command {
                SequenceInspector(item: editor.binding(for: item))
                    .id(item.id)
                    .transition(reduceMotion ? .identity : .offset(y: 8).combined(with: .opacity))
            }
            footer.padding(.top, 12)
        }
        .padding(.bottom, 20)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.17), value: command != nil)
    }

    private func destination(_ index: Int, distance: CGFloat) -> Int {
        min(editor.items.count - 1, max(0, index + Int((distance / rowHeight).rounded())))
    }

    private func displacement(_ index: Int) -> CGFloat {
        guard let drag, let start = editor.items.firstIndex(where: { $0.id == drag.id }) else { return 0 }
        let end = destination(start, distance: drag.distance)
        if index == start { return drag.distance }
        if start < index && index <= end { return -rowHeight }
        if end <= index && index < start { return rowHeight }
        return 0
    }

    private func handle(_ entry: SequenceEntry) -> some View {
        HugeIcon("menu-01")
            .foregroundStyle(.secondary)
            .frame(width: 22, height: rowHeight - 4).contentShape(Rectangle())
            .help("拖动排序")
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .updating($drag) { value, state, _ in state = (entry.id, value.translation.height) }
                .onEnded { value in
                    guard let start = editor.items.firstIndex(where: { $0.id == entry.id }) else { return }
                    let end = destination(start, distance: value.translation.height)
                    guard start != end else { return }
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.16)) {
                        editor.move(IndexSet(integer: start), to: end > start ? end + 1 : end)
                    }
                })
    }

    private func entryRow(_ entry: SequenceEntry, currentGroup: Bool = false, selected: Bool = false) -> some View {
        SequenceEntryRow(item: editor.binding(for: entry),
                         ancestors: currentGroup ? Array(editor.ancestors.dropLast()) : editor.ancestors,
                         iconResolver: model.iconResolver, runner: model.runner, handle: handle(entry),
                         delete: { deleting = entry }, currentGroup: currentGroup, selected: selected,
                         dragging: drag?.id == entry.id,
                         otherOwner: { editor.otherOwner(of: $0, for: entry) }) {
            if entry.isGroup { editor.enter(entry) } else { editor.selection = entry.id }
        }
    }

    private func row(_ entry: SequenceEntry) -> some View {
        let selected = entry.id == editor.selection && !entry.isGroup
        return entryRow(entry, selected: selected)
            .frame(height: rowHeight)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let message = editor.problem, editor.loaded {
                Label { Text(message) } icon: { HugeIcon("alert-02", size: 15) }
                    .foregroundStyle(.orange).lineLimit(3).help(message)
            } else if editor.loaded {
                Label {
                    Text(editor.dirty ? "等待同步" : "已同步到 preluderc")
                } icon: {
                    HugeIcon(editor.dirty ? "clock-01" : "checkmark-circle-02", size: 15)
                }
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if editor.dirty {
                    Button("放弃修改") { discard = true }
                    if !editor.conflict { Button("立即同步") { editor.save() } }
                }
                if let item = selectedCommand {
                    SequenceRunButton(item: item, runner: model.runner)
                }
                Button { model.openConfig() } label: {
                    Label { Text("打开配置文件") } icon: { HugeIcon("source-code", size: 15) }
                }
                .help(model.configURL.path)
            }
            .fixedSize()
        }
        .font(.system(size: 12)).buttonStyle(.borderless)
    }
}

extension SequenceEntry {
    var displayName: String { name.isEmpty ? (isGroup ? "未命名分组" : "未命名指令") : name }
}

struct SequenceGlyph: View {
    let item: SequenceEntry
    let parentPath: [String]
    let resolver: IslandIcon.Resolver
    let size: CGFloat
    var glyphSize: CGFloat?

    static func defaultIcon(isGroup: Bool) -> String {
        isGroup ? "folder-01" : "flash"
    }

    var body: some View {
        let icon = resolver.resolve(name: item.iconName, script: item.isGroup ? nil : item.script)
            ?? .huge(Self.defaultIcon(isGroup: item.isGroup))
        ShortcutIcon(icon: icon, tint: item.iconTint(parentPath: parentPath), size: size, glyphSize: glyphSize)
            .accessibilityHidden(true)
    }
}
