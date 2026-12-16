import SwiftUI

struct InvalidKeyFeedback: ViewModifier {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shake: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .modifier(HorizontalShake(animatableData: shake))
            .onChange(of: count) { _, _ in
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.22)) { shake += 1 }
            }
    }
}

private struct HorizontalShake: GeometryEffect {
    var amount: CGFloat = 5
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(
            translationX: amount * sin(animatableData * .pi * 2 * shakes),
            y: 0
        ))
    }
}
