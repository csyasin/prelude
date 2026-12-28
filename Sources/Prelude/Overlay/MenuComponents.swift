import SwiftUI
import PreludeCore

private struct KeyOptionRow: View {
    let roundedKeys: Bool
    let node: KeyNode
    let icon: MenuIcon?

    var body: some View {
        HStack(spacing: 0) {
            ShortcutIcon(icon: icon ?? .huge(MenuIcon.defaultName(isGroup: node.binding == nil)),
                         tint: node.iconTint, size: MenuGrid.iconSize)
                .fixedSize().padding(.trailing, 10)
            Text(node.label)
                .font(.system(size: MenuGrid.labelSize, weight: .medium))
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
                    .frame(width: MenuGrid.keyWidth, height: 26)
                    .background(Color(white: 0.10), in: RoundedRectangle(cornerRadius: 7))
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("按 \(node.keyAccessibilityLabel)，\(node.label)")
    }
}

/// Keep the actual shortcuts visible whenever the last valid tree is still in use.
struct MenuWarning: View {
    static let height: CGFloat = 40
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("沿用上次有效配置 · ⌘, 打开偏好设置")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.orange)
                .minimumScaleFactor(0.8)
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.75))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .leading)
    }
}

struct KeyOptionGrid: View {
    let grid: MenuGrid
    let width: CGFloat
    let icons: [String: MenuIcon]
    var roundedKeys = false

    var body: some View {
        if grid.scale == 1 {
            rows.frame(width: max(0, width), alignment: .top)
        } else if grid.scale > 0 {
            rows.frame(width: width / grid.scale)
                .scaleEffect(grid.scale, anchor: .topLeading)
                .frame(width: width, height: grid.height, alignment: .topLeading)
        }
    }

    private var rows: some View {
        HStack(alignment: .top, spacing: MenuGrid.columnGap) {
            ForEach(Array(grid.columns.enumerated()), id: \.offset) { _, column in
                VStack(spacing: 0) {
                    ForEach(column, id: \.key) { node in
                        KeyOptionRow(roundedKeys: roundedKeys, node: node, icon: icons[node.key])
                            .frame(height: MenuGrid.rowHeight)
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
