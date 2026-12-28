import AppKit
import SwiftUI
import PreludeCore

// A borderless SwiftUI Menu only tracks clicks within its text line.
// Use a native pull-down sized to the glass circle, including its edges.
struct AddMenu: NSViewRepresentable {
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
            let icon = MenuIcon.defaultName(isGroup: isGroup)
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

struct CircleButtonGlass: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Circle())
        } else {
            content.background(.regularMaterial, in: Circle())
        }
    }
}
