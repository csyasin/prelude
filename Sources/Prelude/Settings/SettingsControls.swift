import SwiftUI

struct SettingsControlFrame: ViewModifier {
    var focused = false
    var interactive = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        let highlighted = enabled && interactive && (hovered || focused)
        let border = highlighted ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.10)
        content
            .frame(width: 145, height: 32)
            .background(highlighted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06), in: shape)
            .overlay {
                shape.strokeBorder(focused ? Color.accentColor : border, lineWidth: focused ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .onHover { if interactive { hovered = $0 } }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: highlighted)
    }
}

struct ContinuousModifierControl: View {
    @SwiftUI.Binding var selection: ShortcutModifier
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight
    @State private var hovered: ShortcutModifier?

    var body: some View {
        HStack(spacing: 1) {
            ForEach(ShortcutModifier.allCases, id: \.self) { modifier in
                let selected = selection == modifier
                Button {
                    if !selected { selection = modifier }
                } label: {
                    HugeIcon(modifier.iconName, size: 16)
                        .foregroundStyle(Color.primary.opacity(selected || hovered == modifier ? 1 : 0.72))
                        .frame(width: 34, height: 26)
                        .background {
                            let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
                            if selected {
                                shape.fill(Color.accentColor.opacity(0.16))
                                    .overlay(shape.strokeBorder(Color.accentColor.opacity(0.5), lineWidth: 1))
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            } else if hovered == modifier {
                                shape.fill(Color.primary.opacity(0.08))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? modifier : nil }
                .help(modifier.displayName)
                .accessibilityLabel(modifier.displayName)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .modifier(SettingsControlFrame())
        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("连续执行修饰键")
    }
}

struct ExpansionDelayControl: View {
    @AppStorage(AppModel.expansionDelayKey) private var delay = AppModel.defaultExpansionDelay
    @State private var draft = ""
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: 5) {
            adjustButton(increasing: false)
            TextField("展开延迟", text: $draft)
                .labelsHidden()
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .multilineTextAlignment(.trailing)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .frame(width: 44)
                .focused($editing)
                .accessibilityLabel("展开延迟（毫秒）")
                .onAppear { draft = String(delay) }
                .onChange(of: draft) { previous, value in
                    guard !value.isEmpty else { return }
                    guard value.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(value) else {
                        draft = previous
                        return
                    }
                    delay = number
                }
                .onChange(of: editing) { _, focused in
                    if !focused { draft = String(delay) }
                }
                .onSubmit { editing = false }
            Text("毫秒").font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.trailing, 6)
            adjustButton(increasing: true)
        }
        .modifier(SettingsControlFrame(focused: editing))
    }

    private func adjustButton(increasing: Bool) -> some View {
        let step = 50
        return Button {
            editing = false
            let value = increasing ? delay + step : max(0, delay - step)
            delay = value
            draft = String(value)
        } label: {
            HugeIcon(increasing ? "plus" : "minus", size: 14)
                .frame(width: 26, height: 26)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .disabled(increasing ? delay > Int.max - step : delay == 0)
        .accessibilityLabel(increasing ? "增加 50 毫秒" : "减少 50 毫秒")
    }
}
