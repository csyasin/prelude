import SwiftUI
import PreludeCore

struct RoundedKeycap: ViewModifier {
    var highlighted = false
    var outlined = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let tint = highlighted ? Color.accentColor : Color.primary
        content
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .padding(.horizontal, 9)
            .frame(minWidth: IslandMenuLayout.keyWidth, minHeight: 28)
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

    // The process-randomized hash keeps a shortcut's tint stable across view
    // updates and config reloads without writing anything to the user's file.
    private static let palette = ["FF5775", "FF9D42", "FFD351", "56DB90", "33D9C2",
                                  "51CCFF", "619AFF", "B692FF", "F48BE7"]
    private var tintHex: String {
        node.colorHex ?? Self.palette[Int(UInt(bitPattern: node.id.hashValue) % UInt(Self.palette.count))]
    }

    @ViewBuilder private var badge: some View {
        let tint = Color(iconHex: tintHex)
        let size = IslandMenuLayout.iconSize
        switch icon ?? .symbol(node.binding == nil ? "folder.fill" : "bolt.fill") {
        case .application(let image):
            Image(nsImage: image)
                .resizable().scaledToFit()
                .frame(width: size, height: size)
                .background(tint.opacity(node.colorHex == nil ? 0 : 0.22), in: RoundedRectangle(cornerRadius: 10))
        case .symbol(let name):
            tint.frame(width: size, height: size)
                .mask {
                    Image(systemName: name)
                        .font(.system(size: 15, weight: .semibold))
                        .symbolRenderingMode(.monochrome)
                }
                .background(tint.relativeLuminance < 0.14 ? Color.white.opacity(0.68) : tint.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 10))
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            badge.fixedSize().padding(.trailing, 10)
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
            if roundedKeys || node.key == " " {
                Text(node.keyDisplay)
                    .foregroundStyle(.white.opacity(0.88))
                    .modifier(RoundedKeycap())
            } else {
                Text(node.keyDisplay)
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
        Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.gray)
            .frame(width: BreadcrumbLayout.separatorWidth)
            .padding(.horizontal, BreadcrumbLayout.separatorSpacing)
    }
}
