import AppKit
import SwiftUI
import PreludeCore

struct SequenceEditorView: View {
    @ObservedObject var editor: SequenceEditor
    @ObservedObject var model: AppModel
    @State private var deleting: SequenceEntry?
    @State private var discard = false
    @GestureState private var drag: (id: UUID, distance: CGFloat)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let rowHeight: CGFloat = 50

    var body: some View {
        VStack(spacing: 16) {
            if editor.loaded {
                navigation
                HStack(alignment: .top, spacing: 20) {
                    browser.frame(width: 244)
                    if let item = editor.selected {
                        SequenceInspector(item: editor.binding(for: item), ancestors: editor.ancestors,
                                          iconResolver: model.iconResolver, runner: model.runner, open: { child in
                                              editor.enter(item)
                                              if let child { editor.selection = child }
                                          }, remove: { deleting = item })
                            .id(item.id)
                    } else {
                        ContentUnavailableView {
                            Label("添加第一个按键", systemImage: "keyboard")
                        } actions: {
                            Button("新建指令") { editor.add() }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else {
                ContentUnavailableView("配置暂不可用", systemImage: "doc.badge.ellipsis",
                                       description: Text(editor.problem ?? "正在读取配置文件"))
            }
            footer
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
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

    private var navigation: some View {
        HStack(spacing: 10) {
            breadcrumb("Leader", depth: 0)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(editor.ancestors.enumerated()), id: \.element.id) { index, group in
                            Image(systemName: "chevron.right").font(.caption.bold())
                                .foregroundStyle(.tertiary).accessibilityHidden(true)
                            breadcrumb(group.displayName, depth: index + 1).id(group.id)
                        }
                    }
                }
                .onChange(of: editor.path, initial: true) { _, path in
                    if let last = path.last { proxy.scrollTo(last, anchor: .trailing) }
                }
            }
            .frame(height: 30)
            Menu {
                Button("新建指令", systemImage: "terminal") { editor.add() }
                Button("新建分组", systemImage: "folder.badge.plus") { editor.add(group: true) }
            } label: {
                Label("添加", systemImage: "plus").font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 14).frame(height: 30)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
            }
            .menuIndicator(.hidden).menuStyle(.borderlessButton).fixedSize()
        }
        .buttonStyle(.plain)
    }

    private func breadcrumb(_ title: String, depth: Int) -> some View {
        let current = depth == editor.path.count
        return Button { editor.back(to: depth) } label: {
            Text(title)
                .font(.system(size: 14, weight: current ? .semibold : .medium))
                .foregroundStyle(current ? .primary : .secondary)
                .lineLimit(1)
                .frame(height: 30)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private var browser: some View {
        let footer: CGFloat = 42
        let inset: CGFloat = 8
        let shape = RoundedRectangle(cornerRadius: 18)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(editor.items.enumerated()), id: \.element.id) { index, entry in
                        row(entry)
                            .frame(height: rowHeight)
                            .sequenceRowBlur(inset: inset)
                            .offset(y: displacement(index))
                            .zIndex(entry.id == drag?.id ? 1 : 0)
                            .id(entry.id)
                    }
                }
                .padding(inset)
                .background(SequenceScrollerStyle())
            }
            .scrollBounceBehavior(.basedOnSize)
            .contentMargins(.vertical, 10, for: .scrollIndicators)
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: footer) }
            .mask { SequenceScrollMask(top: 18, bottom: footer + inset) }
            .onChange(of: editor.selection) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
        .overlay(alignment: .bottom) {
            HStack {
                Text("\(editor.items.count) 项")
                Spacer()
                Label("拖动排序", systemImage: "line.3.horizontal")
            }
            .foregroundStyle(.secondary).font(.caption)
            .padding(.horizontal, 14)
            .frame(height: footer)
            .contentShape(Rectangle())
        }
        .background(.quaternary.opacity(0.38), in: shape)
        .clipShape(shape)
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
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11)).foregroundStyle(.secondary)
            .frame(width: 22, height: 40).contentShape(Rectangle())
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

    private func row(_ entry: SequenceEntry) -> some View {
        let selected = entry.id == editor.selection
        return HStack(spacing: 6) {
            handle(entry)
            HStack(spacing: 9) {
                SequenceGlyph(item: entry, parentPath: editor.ancestors.map(\.key), resolver: model.iconResolver, size: 28)
                Text(entry.displayName).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
                Text(entry.keyLabel).font(.system(size: 11, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { editor.selection = entry.id }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { editor.selection = entry.id }
            if entry.isGroup {
                Button { editor.enter(entry) } label: {
                    Image(systemName: "chevron.right").font(.caption.bold()).frame(width: 18, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("进入分组").accessibilityLabel("进入\(entry.displayName)")
            }
        }
        .frame(height: 46).padding(.horizontal, 9)
        .background(selected ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 12))
        .background(drag?.id == entry.id ? Color(nsColor: .controlBackgroundColor) : .clear,
                    in: RoundedRectangle(cornerRadius: 12))
        .contextMenu {
            if entry.isGroup {
                Button("进入分组", systemImage: "folder") { editor.enter(entry) }
            }
            Button("删除", systemImage: "trash", role: .destructive) { deleting = entry }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let message = editor.problem, editor.loaded {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).lineLimit(3).help(message)
            } else if editor.loaded {
                Label(editor.dirty ? "等待同步" : "已同步到 preluderc",
                      systemImage: editor.dirty ? "clock" : "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if editor.dirty {
                Button("放弃修改") { discard = true }
                if !editor.conflict { Button("立即同步") { editor.save() } }
            }
            Button { model.openConfig() } label: {
                Label("打开配置文件", systemImage: "arrow.up.forward.square")
            }
            .help(model.configURL.path)
        }
        .font(.system(size: 12)).buttonStyle(.borderless)
    }
}

extension SequenceEntry {
    var displayName: String { name.isEmpty ? (isGroup ? "未命名分组" : "未命名指令") : name }
    var keyLabel: String { key.isEmpty ? "?" : key == " " ? "Space" : key.uppercased() }
}

struct SequenceGlyph: View {
    let item: SequenceEntry
    let parentPath: [String]
    let resolver: IslandIcon.Resolver
    let size: CGFloat

    var body: some View {
        let icon = resolver.resolve(symbol: item.symbol, script: item.isGroup ? nil : item.script)
        ShortcutIcon(icon: icon ?? .symbol(item.isGroup ? "folder.fill" : "bolt.fill"),
                     tint: item.iconTint(parentPath: parentPath), size: size)
            .accessibilityHidden(true)
    }
}
