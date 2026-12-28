import SwiftUI
import PreludeCore

struct KeycapLabel: View {
    let label: String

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
        HugeIcon(name, size: 18)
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
            .frame(minWidth: square ? nil : MenuGrid.keyWidth, minHeight: Self.height)
            .background(tint.opacity(highlighted ? 0.15 : 0.09), in: shape)
            .overlay {
                if outlined {
                    shape.strokeBorder(tint.opacity(highlighted ? 0.45 : 0.10), lineWidth: 1)
                }
            }
            .fixedSize()
    }
}
