import AppKit
import SwiftUI
import QuartzCore

/// Core Animation moves soft radial lights without redrawing the SwiftUI tree.
struct FlowingEdgeLight: NSViewRepresentable {
    var active: Bool
    var reduceMotion: Bool
    var pressed: Bool

    func makeNSView(context: Context) -> EdgeLightSurface { EdgeLightSurface() }
    func updateNSView(_ view: EdgeLightSurface, context: Context) {
        view.configure(active: active, reduceMotion: reduceMotion, pressed: pressed)
    }
}

final class EdgeLightSurface: NSView {
    override var isOpaque: Bool { false }
    private var active = false
    private var reduced = false
    private var renderedSize = CGSize.zero
    private var pressed = false
    private var resolvedAccent = NSColor.controlAccentColor.usingColorSpace(.sRGB)
    private var glowColors: [(layer: CAGradientLayer, resting: [CGColor], pressed: [CGColor])] = []
    private var edgeLayers: [(layer: CALayer, horizontal: Bool)] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = true
        NotificationCenter.default.addObserver(self, selector: #selector(refreshAccent(_:)),
                                               name: NSColor.systemColorsDidChangeNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @objc private func refreshAccent(_ notification: Notification) {
        let color = NSColor.controlAccentColor.usingColorSpace(.sRGB)
        guard resolvedAccent != color else { return }
        resolvedAccent = color
        if active { rebuild() }
    }

    func configure(active: Bool, reduceMotion: Bool, pressed: Bool) {
        let needsRebuild = self.active != active || reduced != reduceMotion
        let changedPress = self.pressed != pressed
        self.active = active
        reduced = reduceMotion
        self.pressed = pressed
        if needsRebuild {
            rebuild()
        } else if active, !reduced, changedPress {
            updatePressure(animated: true)
        }
    }

    private func updatePressure(animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // Scale only perpendicular to each edge. The existing drifting lights
        // and slow breathing continue independently inside these containers.
        let target = pressed && !reduced ? 1.45 : 1.0
        for (edge, horizontal) in edgeLayers {
            let key = horizontal ? "transform.scale.y" : "transform.scale.x"
            let current = animated ? (edge.presentation()?.value(forKeyPath: key) as? NSNumber)?.doubleValue
                ?? (edge.value(forKeyPath: key) as? NSNumber)?.doubleValue ?? 1 : target
            edge.setValue(target, forKeyPath: key)
            edge.removeAnimation(forKey: "pressure")
            if animated {
                edge.add(pressureAnimation(keyPath: key, from: current, to: target), forKey: "pressure")
            }
        }
        for glow in glowColors {
            let colors = pressed && !reduced ? glow.pressed : glow.resting
            let current = animated ? glow.layer.presentation()?.colors ?? glow.layer.colors ?? glow.resting : colors
            glow.layer.colors = colors
            glow.layer.removeAnimation(forKey: "pressureBrightness")
            if animated {
                glow.layer.add(pressureAnimation(keyPath: "colors", from: current, to: colors), forKey: "pressureBrightness")
            }
        }
    }

    private func pressureAnimation(keyPath: String, from: Any, to: Any) -> CASpringAnimation {
        let spring = CASpringAnimation(keyPath: keyPath)
        spring.fromValue = from
        spring.toValue = to
        spring.mass = 1
        spring.stiffness = pressed ? 420 : 230
        // The same critically damped rhythm drives thickness and brightness.
        spring.damping = 2 * sqrt(spring.stiffness)
        spring.initialVelocity = 0
        spring.duration = spring.settlingDuration
        return spring
    }

    override func layout() {
        super.layout()
        if renderedSize != bounds.size { rebuild() }
    }

    private func rebuild() {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        edgeLayers.removeAll(keepingCapacity: true)
        glowColors.removeAll(keepingCapacity: true)
        renderedSize = bounds.size
        guard active, bounds.width > 0, bounds.height > 0 else { return }
        let colors = [resolvedAccent ?? NSColor.controlAccentColor,
                      NSColor(srgbRed: 0.24, green: 0.62, blue: 1, alpha: 1),
                      NSColor(srgbRed: 0.73, green: 0.39, blue: 0.96, alpha: 1)]
        let now = CACurrentMediaTime()
        for edge in 0..<4 {
            let horizontal = edge < 2
            let container = CALayer()
            container.bounds = bounds
            let anchor = horizontal
                ? CGPoint(x: 0.5, y: edge == 0 ? 0 : 1)
                : CGPoint(x: edge == 2 ? 0 : 1, y: 0.5)
            container.anchorPoint = anchor
            container.position = CGPoint(x: bounds.width * anchor.x, y: bounds.height * anchor.y)
            layer.addSublayer(container)
            edgeLayers.append((container, horizontal))
            let length = horizontal ? bounds.width : bounds.height
            let lightCount = Int.random(in: 3...5)
            for _ in 0..<lightCount {
                addGlow(to: container, edge: edge, length: length, palette: colors, now: now)
            }
        }
        if pressed && !reduced { updatePressure(animated: false) }
    }

    private func addGlow(to container: CALayer, edge: Int, length: CGFloat, palette: [NSColor], now: CFTimeInterval) {
        let horizontal = edge < 2
        let span = max(300, length * CGFloat.random(in: 0.35...0.85))
        let depth = CGFloat.random(in: 140...240)
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        guard let base = palette.randomElement()?.usingColorSpace(.deviceRGB) else { return }
        let color = NSColor(hue: base.hueComponent,
                            saturation: min(1, base.saturationComponent * 1.25 + 0.12),
                            brightness: base.brightnessComponent * CGFloat.random(in: 0.85...0.96), alpha: 1)
        let alphas: [CGFloat] = [0.96, 0.48, 0.12, 0.0]
        let resting = alphas.map { color.withAlphaComponent($0).cgColor }
        // A small luminance lift preserves the existing opacity envelope.
        let brighter = NSColor(srgbRed: min(1, color.redComponent * 1.10),
                               green: min(1, color.greenComponent * 1.10),
                               blue: min(1, color.blueComponent * 1.10), alpha: 1)
        let highlighted = alphas.map { brighter.withAlphaComponent($0).cgColor }
        glow.colors = resting
        glowColors.append((glow, resting, highlighted))
        glow.locations = [0, 0.28, 0.62, 1]
        glow.bounds = CGRect(x: 0, y: 0, width: horizontal ? span : depth,
                             height: horizontal ? depth : span)
        let inset = CGFloat.random(in: 12...36)
        let fixed: CGFloat = edge == 0 || edge == 2 ? -inset : (horizontal ? bounds.height : bounds.width) + inset
        let along = CGFloat.random(in: 0...length)
        glow.position = horizontal ? CGPoint(x: along, y: fixed) : CGPoint(x: fixed, y: along)
        glow.opacity = Float.random(in: 0.7...0.95)
        container.addSublayer(glow)
        if !reduced { animate(glow, horizontal: horizontal, span: span, length: length, now: now) }
    }

    private func animate(_ glow: CAGradientLayer, horizontal: Bool, span: CGFloat,
                         length: CGFloat, now: CFTimeInterval) {
        // Each light crosses the edge at its own phase. It fades before
        // wrapping, so neither the color nor position jumps at the seam.
        let travel = CABasicAnimation(keyPath: horizontal ? "position.x" : "position.y")
        travel.fromValue = -span * 0.45
        travel.toValue = length + span * 0.45
        if Bool.random() {
            swap(&travel.fromValue, &travel.toValue)
        }
        let envelope = CAKeyframeAnimation(keyPath: "opacity")
        envelope.values = [0, Double.random(in: 0.72...1), Double.random(in: 0.55...0.95), 0]
        envelope.keyTimes = [0, 0.2, 0.8, 1]
        envelope.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3)
        let flow = CAAnimationGroup()
        flow.duration = Double.random(in: 11...23)
        travel.duration = flow.duration
        envelope.duration = flow.duration
        flow.animations = [travel, envelope]
        flow.repeatCount = .infinity
        flow.beginTime = now - flow.duration * Double.random(in: 0...1)
        glow.add(flow, forKey: "flow")

        let breath = CABasicAnimation(keyPath: horizontal ? "transform.scale.y" : "transform.scale.x")
        breath.fromValue = Double.random(in: 0.6...0.85)
        breath.toValue = Double.random(in: 1.15...1.6)
        breath.duration = Double.random(in: 2...4.8)
        breath.autoreverses = true
        breath.repeatCount = .infinity
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        breath.beginTime = now - Double.random(in: 0...8)
        glow.add(breath, forKey: "breath")
    }
}
