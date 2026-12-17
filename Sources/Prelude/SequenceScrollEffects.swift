import AppKit
import SwiftUI

extension View {
    /// The scroll viewport already excludes pinned safe-area insets.
    func sequenceRowBlur(inset: CGFloat) -> some View {
        visualEffect { row, geometry in
            let viewport = geometry.bounds(of: .scrollView) ?? .infinite
            let distance = min(-viewport.minY, viewport.maxY - geometry.size.height)
            let progress = min(1, max(0, (inset - distance) / max(1, geometry.size.height)))
            return row.blur(radius: 5 * progress * progress)
        }
    }
}

struct SequenceScrollMask: View {
    let top: CGFloat
    let bottom: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: top)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: bottom)
        }
    }
}

/// Keep AppKit's scroll tracking, accessibility and automatic overlay behavior.
struct SequenceScrollerStyle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Attachment() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class Attachment: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, let scroll = enclosingScrollView,
                  !(scroll.verticalScroller is SidebarScroller) else { return }
            scroll.verticalScroller = SidebarScroller(frame: scroll.verticalScroller?.frame ?? .zero)
        }
    }

    private final class SidebarScroller: NSScroller {
        override class var isCompatibleWithOverlayScrollers: Bool { true }

        override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {
            drawCapsule(in: slotRect, opacity: 0.06)
        }

        override func drawKnob() {
            drawCapsule(in: rect(for: .knob), opacity: isHighlighted ? 0.32 : 0.20)
        }

        private func drawCapsule(in rect: NSRect, opacity: CGFloat) {
            let width = min(9, rect.width)
            let track = rect.insetBy(dx: (rect.width - width) / 2, dy: 0)
            NSColor.labelColor.withAlphaComponent(opacity).setFill()
            NSBezierPath(roundedRect: track, xRadius: width / 2, yRadius: width / 2).fill()
        }
    }
}
