import SwiftUI
import PreludeCore

/// Shared controls for the current breadcrumb and its children. Only the background
/// selects or navigates, so changing a name or icon leaves the script in place.
struct SequenceEntryRow<Handle: View>: View {
    @SwiftUI.Binding var item: SequenceEntry
    let ancestors: [SequenceEntry]
    let iconResolver: MenuIcon.Resolver
    let runner: ActionRunner?
    let handle: Handle
    let delete: () -> Void
    let currentGroup: Bool
    let selected: Bool
    let dragging: Bool
    let otherOwner: (String) -> String?
    let activate: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var editing = false
    @State private var recording = false
    @State private var keyError: String?
    @FocusState private var keyFocused: Bool

    private var parentPath: [String] { ancestors.map(\.key) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if currentGroup {
                // Leave the space between the group actions and key path clickable behind the row.
                controls
            } else {
                HStack(spacing: 6) {
                    handle
                    controls
                }
                .padding(.horizontal, 8)
                .background { rowBackground }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active: hovering = true
                    case .ended: hovering = false
                    }
                }
            }
            if currentGroup, let keyError {
                Text(keyError).foregroundStyle(.orange).font(.caption)
                    .lineLimit(2).help(keyError)
            }
        }
        .font(.system(size: 15, weight: .medium))
    }

    private var rowBackground: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(dragging ? Color(nsColor: .controlBackgroundColor) : Color.primary)
            .opacity(dragging ? 1 : (selected ? 0.11 : 0))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selected)
            .padding(.vertical, 2)
            .allowsHitTesting(false)
    }

    private var controls: some View {
        HStack(spacing: currentGroup ? 7 : 9) {
            SequenceGlyph(item: item, parentPath: parentPath, resolver: iconResolver,
                          size: RoundedKeycap.height, glyphSize: 17)
                .allowsHitTesting(false)
            Text(verbatim: item.displayName)
                .fontWeight(currentGroup ? .semibold : .medium)
                .lineLimit(1).help(item.displayName).allowsHitTesting(currentGroup)
                .accessibilityAddTraits(currentGroup ? .isSelected : [])
            if item.isGroup && !currentGroup { groupBadge }
            if currentGroup {
                actions
            } else if let keyError {
                Text(keyError).foregroundStyle(.orange)
                    .font(.caption).lineLimit(2).help(keyError)
            }
            Spacer(minLength: 0)
            if !currentGroup { actions }
            if currentGroup && !ancestors.isEmpty { prefix }
            keyButton
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, minHeight: currentGroup ? 34 : nil,
               maxHeight: currentGroup ? 34 : .infinity)
        .background {
            if !currentGroup {
                Button(action: activate) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.isGroup ? "进入\(item.displayName)，\(item.children.count) 项" : "选择\(item.displayName)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var groupBadge: some View {
        HStack(spacing: 3) {
            Text("\(item.children.count) 项")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
            HugeIcon("chevron-right", size: 11)
                .offset(x: hovering && !reduceMotion ? 2 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovering)
        }
        .foregroundStyle(Color.primary.opacity(0.72))
        .padding(.leading, 7).padding(.trailing, 4)
        .frame(height: 19)
        .background(Color.primary.opacity(0.08), in: Capsule())
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var actions: some View {
        HStack(spacing: 2) {
            if !currentGroup && !item.isGroup {
                SequenceRunButton(item: item, runner: runner, inline: true)
                    .labelStyle(.iconOnly)
                    .buttonStyle(RowActionStyle(color: .green))
                    .accessibilityLabel("运行\(item.displayName)")
            }
            Button { editing = true } label: {
                HugeIcon("square-pen")
            }
            .buttonStyle(RowActionStyle(color: .blue))
            .help("编辑名称、图标和颜色")
            .accessibilityLabel("编辑\(item.displayName)的名称、图标和颜色")
            .popover(isPresented: $editing) {
                SequenceDetailsEditor(draft: item, parentPath: parentPath, iconResolver: iconResolver) { updated in
                    var entry = item
                    entry.name = updated.name
                    entry.iconName = updated.iconName
                    entry.color = updated.color
                    if entry != item { item = entry }
                }
            }
            Button(action: delete) { HugeIcon("delete-02") }
                .buttonStyle(RowActionStyle(color: .red))
                .accessibilityLabel("删除\(item.displayName)")
                .help("删除\(item.displayName)")
        }
        // Reserve these slots so hovering never shifts the key path or truncates the name.
        .fixedSize()
        .opacity(showActions ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: showActions)
        .allowsHitTesting(showActions)
    }

    private var showActions: Bool { currentGroup || selected || hovering || voiceOver }

    private var prefix: some View {
        let path = (ancestors + [item]).map(\.keyAccessibilityLabel).joined(separator: " › ")
        let visible = ancestors.suffix(recording ? 1 : 2)
        return HStack(spacing: 6) {
            if visible.count < ancestors.count {
                HugeIcon("more-horizontal", size: 14)
            }
            ForEach(visible) { group in
                SequenceKeycap(label: group.keyLabel)
                HugeIcon("chevron-right", size: 13).foregroundStyle(.tertiary)
            }
        }
        .fixedSize()
        .foregroundStyle(.secondary)
        .help(path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("按键路径 \(path)")
    }

    private var keyButton: some View {
        Button {
            if !currentGroup && !item.isGroup { activate() }
            recording.toggle()
            keyFocused = recording
            keyError = nil
        } label: {
            if recording || item.key.isEmpty {
                Text(recording ? "请按键…" : "录入按键")
                    .modifier(RoundedKeycap(highlighted: true, outlined: true))
            } else {
                SequenceKeycap(label: item.keyLabel, highlighted: currentGroup)
            }
        }
        .fixedSize()
        .help("点击录入按键")
        .focusable().focused($keyFocused).focusEffectDisabled()
        .accessibilityLabel("录入\(item.displayName)的按键").accessibilityValue(item.keyAccessibilityLabel)
        .onChange(of: keyFocused) { _, focused in
            if !focused { recording = false; keyError = nil }
        }
        .onKeyPress { press in
            guard recording else { return .ignored }
            if press.key == .escape || press.key == .tab {
                recording = false
                keyError = nil
                return press.key == .tab ? .ignored : .handled
            }
            let key = press.characters.lowercased()
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty,
                  SequenceKey.isValid(key) else {
                keyError = "请按字母、数字、空格或符号键（# 除外）。"
                return .handled
            }
            if let owner = otherOwner(key) {
                keyError = "按键已用于“\(owner)”"
                return .handled
            }
            item.key = key
            recording = false
            keyFocused = false
            keyError = nil
            return .handled
        }
    }
}

private struct SequenceKeycap: View {
    let label: String
    var highlighted = false

    var body: some View {
        KeycapLabel(label: label)
            .modifier(RoundedKeycap(highlighted: highlighted, outlined: true, square: true))
    }
}

private struct RowActionStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        ActionLabel(configuration: configuration, color: color)
    }

    private struct ActionLabel: View {
        let configuration: ButtonStyleConfiguration
        let color: Color
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovered = false

        var body: some View {
            let active = enabled && (hovered || configuration.isPressed)
            configuration.label
                .foregroundStyle(active ? color : Color(nsColor: .secondaryLabelColor))
                .frame(width: 28, height: 30)
                .background {
                    Circle().fill(.primary.opacity(active ? 0.09 : 0))
                }
                .contentShape(Rectangle())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: active)
                .opacity(!enabled ? 0.35 : configuration.isPressed ? 0.6 : 1)
                .onHover { hovered = $0 }
        }
    }
}

/// The row and footer run the same current draft without changing selection.
struct SequenceRunButton: View {
    let item: SequenceEntry
    let runner: ActionRunner?
    var inline = false

    var body: some View {
        Button {
            runner?.run(item.script, label: item.displayName)
        } label: {
            Label { Text("运行测试") } icon: { HugeIcon("play", size: inline ? 17 : 15) }
        }
        .disabled(runner == nil || item.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .help(runner == nil ? "预览模式下不执行脚本" :
              (inline ? "运行“\(item.displayName)”" : "立即执行输入框中的脚本"))
    }
}
