import SwiftUI

extension View {
    /// Only the header floats. The list and its native indicator stop at the inspector's top edge.
    func sequenceBars<Header: View, Inspector: View>(
        rowHeight: CGFloat,
        topFade: Binding<Double>,
        @ViewBuilder header: () -> Header,
        @ViewBuilder inspector: () -> Inspector
    ) -> some View {
        VStack(spacing: 0) {
            if #available(macOS 26.0, *) {
                self
                    // Keep the first icon aligned with the native scroller's 3 pt inset.
                    .contentMargins(.top, 3 - (rowHeight - RoundedKeycap.height) / 2, for: .scrollContent)
                    .scrollEdgeEffectStyle(.soft, for: .top)
                    .scrollEdgeEffectHidden(for: .bottom)
                    // Reveal the fade only as content moves under the header.
                    .onScrollGeometryChange(for: Double.self) { geometry in
                        let offset = geometry.contentOffset.y + geometry.contentInsets.top
                        return min(1, max(0, offset / 6))
                    } action: { _, progress in
                        topFade.wrappedValue = progress
                    }
                    .safeAreaInset(edge: .top, spacing: 0, content: header)
            } else {
                header()
                self
            }
            inspector()
        }
    }
}
