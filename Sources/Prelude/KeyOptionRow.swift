import SwiftUI
import PreludeCore

struct KeycapLabel: View {
    let label: String
    var compact = false

    var body: some View {
        switch label {
        case SequenceKey.spaceSymbol:
            keyIcon("space").accessibilityLabel("空格键")
        case Leader.tabSymbol:
            keyIcon("arrow-right-to-line").accessibilityLabel("Tab 键")
        default:
            Text(label)
        }
    }

    private func keyIcon(_ name: String) -> some View {
        HugeIcon(name, size: compact ? 14 : 18)
    }
}

struct RoundedKeycap: ViewModifier {
    var highlighted = false
    var outlined = false
    var square = false
    static let height: CGFloat = 28

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let tint = highlighted ? Color.accentColor : Color.primary
        content
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .padding(.horizontal, square ? 0 : 9)
            .frame(width: square ? Self.height : nil, height: square ? Self.height : nil)
            .frame(minWidth: square ? nil : IslandMenuLayout.keyWidth, minHeight: Self.height)
            .background(tint.opacity(highlighted ? 0.15 : 0.09), in: shape)
            .overlay {
                if outlined {
                    shape.strokeBorder(tint.opacity(highlighted ? 0.45 : 0.10), lineWidth: 1)
                }
            }
            .fixedSize()
    }
}

private struct KeyOptionRow: View {
    let roundedKeys: Bool
    let node: KeyNode
    let icon: IslandIcon?

    var body: some View {
        HStack(spacing: 0) {
            ShortcutIcon(icon: icon ?? .huge(node.binding == nil ? "folder-01" : "flash"),
                         tint: node.iconTint, size: IslandMenuLayout.iconSize)
                .fixedSize().padding(.trailing, 10)
            Text(node.label)
                .font(.system(size: IslandMenuLayout.labelSize, weight: .medium))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .truncationMode(.tail)
            if node.binding == nil {
                Text("\(node.children.count)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.white.opacity(0.09), in: Capsule())
                    .fixedSize()
                    .padding(.leading, 7)
            }
            Spacer(minLength: 14)
            if roundedKeys {
                KeycapLabel(label: node.keyDisplay)
                    .foregroundStyle(.white.opacity(0.88))
                    .modifier(RoundedKeycap())
            } else {
                KeycapLabel(label: node.keyDisplay)
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: IslandMenuLayout.keyWidth, height: 26)
                    .background(Color(white: 0.10), in: RoundedRectangle(cornerRadius: 7))
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("按 \(node.keyAccessibilityLabel)，\(node.label)")
    }
}

/// Only the incoming level moves. The outgoing level fades in place, even
/// when a quick Backspace reverses an unfinished transition.
struct MenuLevelTransition: ViewModifier {
    let path: [String]
    let direction: AppModel.NavigationDirection?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ model: AppModel) {
        path = model.path
        direction = model.navigationDirection
    }

    static func transition(offset: CGFloat) -> AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(x: offset)).animation(.easeOut(duration: 0.15).delay(0.035)),
            removal: .opacity.animation(.easeOut(duration: 0.065))
        )
    }

    func body(content: Content) -> some View {
        let animated = !reduceMotion && direction != nil
        let offset: CGFloat = direction == .forward ? 10 : -10
        content
            .id(path)
            .transition(animated ? Self.transition(offset: offset) : .identity)
            .animation(animated ? .easeOut(duration: 0.18) : nil, value: path)
    }
}

struct KeyOptionGrid: View {
    let columns: [[KeyNode]]
    let icons: [String: IslandIcon]
    var roundedKeys = false

    var body: some View {
        HStack(alignment: .top, spacing: IslandMenuLayout.columnGap) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                VStack(spacing: 0) {
                    ForEach(column) { node in
                        KeyOptionRow(roundedKeys: roundedKeys, node: node, icon: icons[node.id])
                            .frame(height: IslandMenuLayout.rowHeight)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }
}

struct MenuWordmark: View {
    var body: some View {
        Text("PRELUDE")
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .tracking(1.8)
            .foregroundStyle(.white.opacity(0.65))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

struct MenuBreadcrumbs: View {
    let route: BreadcrumbLayout

    var body: some View {
        HStack(spacing: 0) {
            if route.omittedCount > 0 {
                Text("…")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }
            ForEach(Array(route.labels.enumerated()), id: \.offset) { index, label in
                if route.omittedCount > 0 || index > 0 { routeSeparator }
                let current = index == route.labels.count - 1
                Text(label)
                    .font(.system(size: 12, weight: current ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(current ? 0.9 : 0.55))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .layoutPriority(current ? 1 : 0)
            }
        }
    }

    private var routeSeparator: some View {
        HugeIcon("chevron-right", size: 13)
            .foregroundStyle(Color.gray)
            .frame(width: BreadcrumbLayout.separatorWidth)
            .padding(.horizontal, BreadcrumbLayout.separatorSpacing)
    }
}
