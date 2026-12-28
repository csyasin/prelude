import SwiftUI

/// Only the incoming level moves. The outgoing level fades in place, even
/// when a quick Backspace reverses an unfinished transition.
struct MenuLevelTransition: ViewModifier {
    let path: [String]
    let direction: NavigationDirection?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ navigation: NavigationSession) {
        path = navigation.path
        direction = navigation.direction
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
