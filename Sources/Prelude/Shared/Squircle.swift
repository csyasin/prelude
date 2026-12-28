import SwiftUI

extension Path {
    /// Two mirrored cubics approximate a quarter of x⁴ + y⁴ = 1.
    /// Both handles at each straight edge lie on it, so curvature starts and ends at zero.
    mutating func addSquircleCorner(via corner: CGPoint, to end: CGPoint) {
        guard let start = currentPoint else { return }
        func point(_ incoming: CGFloat, _ outgoing: CGFloat) -> CGPoint {
            CGPoint(x: corner.x + (start.x - corner.x) * incoming + (end.x - corner.x) * outgoing,
                    y: corner.y + (start.y - corner.y) * incoming + (end.y - corner.y) * outgoing)
        }

        let inset: CGFloat = 1 - sqrt(sqrt(0.5)) // Diagonal inset at the 45° join.
        let handle: CGFloat = 0.5615 // Fitted to the unit superellipse.
        addCurve(to: point(inset, inset), control1: point(handle, 0), control2: point(2 * inset, 0))
        addCurve(to: end, control1: point(0, 2 * inset), control2: point(0, handle))
    }
}

struct SquircleRectangle: InsettableShape {
    var cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> Self {
        Self(cornerRadius: cornerRadius, insetAmount: insetAmount + amount)
    }

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard !box.isEmpty else { return Path() }
        let radius = max(0, min(cornerRadius - insetAmount, box.width / 2, box.height / 2))
        var path = Path()
        path.move(to: CGPoint(x: box.minX + radius, y: box.minY))
        path.addLine(to: CGPoint(x: box.maxX - radius, y: box.minY))
        path.addSquircleCorner(via: CGPoint(x: box.maxX, y: box.minY),
                               to: CGPoint(x: box.maxX, y: box.minY + radius))
        path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - radius))
        path.addSquircleCorner(via: CGPoint(x: box.maxX, y: box.maxY),
                               to: CGPoint(x: box.maxX - radius, y: box.maxY))
        path.addLine(to: CGPoint(x: box.minX + radius, y: box.maxY))
        path.addSquircleCorner(via: CGPoint(x: box.minX, y: box.maxY),
                               to: CGPoint(x: box.minX, y: box.maxY - radius))
        path.addLine(to: CGPoint(x: box.minX, y: box.minY + radius))
        path.addSquircleCorner(via: CGPoint(x: box.minX, y: box.minY),
                               to: CGPoint(x: box.minX + radius, y: box.minY))
        path.closeSubpath()
        return path
    }
}

/// A shallow attachment to the top screen edge, with or without a hardware
/// notch. The corners morph with the shell, not its text.
struct IslandSilhouette: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let shoulder = max(0, min(topRadius, rect.width / 2, rect.height / 2))
        let left = rect.minX + shoulder
        let right = rect.maxX - shoulder
        let radius = max(0, min(bottomRadius, (right - left) / 2, rect.height - shoulder))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addSquircleCorner(via: CGPoint(x: right, y: rect.minY),
                               to: CGPoint(x: right, y: rect.minY + shoulder))
        path.addLine(to: CGPoint(x: right, y: rect.maxY - radius))
        path.addSquircleCorner(via: CGPoint(x: right, y: rect.maxY),
                               to: CGPoint(x: right - radius, y: rect.maxY))
        path.addLine(to: CGPoint(x: left + radius, y: rect.maxY))
        path.addSquircleCorner(via: CGPoint(x: left, y: rect.maxY),
                               to: CGPoint(x: left, y: rect.maxY - radius))
        path.addLine(to: CGPoint(x: left, y: rect.minY + shoulder))
        path.addSquircleCorner(via: CGPoint(x: left, y: rect.minY),
                               to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
