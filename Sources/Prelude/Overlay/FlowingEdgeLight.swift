import MetalKit
import SwiftUI

struct FlowingEdgeLight: NSViewRepresentable {
    var active: Bool
    var reduceMotion: Bool
    var pressed: Bool

    func makeNSView(context: Context) -> EdgeLightSurface { EdgeLightSurface() }

    func updateNSView(_ view: EdgeLightSurface, context: Context) {
        view.configure(active: active, reduceMotion: reduceMotion, pressed: pressed)
    }

    static func dismantleNSView(_ view: EdgeLightSurface, coordinator: ()) {
        view.configure(active: false, reduceMotion: false, pressed: false)
    }
}

/// Short taps finish their attack. A held key sustains it until release.
struct LightPressure {
    private let attack = 0.105
    private let decay = 0.52
    private var start = -Double.infinity
    private var release = -Double.infinity
    private var initial: Float = 0

    mutating func setPressed(_ pressed: Bool, at now: TimeInterval) {
        if pressed {
            initial = value(at: now)
            start = now
            release = .infinity
        } else {
            release = max(now, start + attack)
        }
    }

    func isChanging(at now: TimeInterval) -> Bool {
        now < start + attack || (now >= release && now < release + decay)
    }

    func value(at now: TimeInterval) -> Float {
        func smooth(_ t: Double) -> Float {
            let x = Float(min(1, max(0, t)))
            return x * x * (3 - 2 * x)
        }
        if now < release {
            return initial + (1 - initial) * smooth((now - start) / attack)
        }
        guard now < release + decay else { return 0 }
        return pow(1 - smooth((now - release) / decay), 1.8)
    }
}

final class EdgeLightSurface: MTKView {
    override var isOpaque: Bool { false }
    private var renderer: AuroraRenderer?
    private var active = false
    private var reduced = false
    private var pressed = false
    private var pressure = LightPressure()
    private var start: TimeInterval = 0

    init(frame: NSRect = .zero) {
        super.init(frame: frame, device: nil)
        isPaused = true
        autoResizeDrawable = false
        preferredFramesPerSecond = 30
        layer?.isOpaque = false
        colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        Task { [weak self] in
            do {
                let renderer = try await AuroraRenderer.shared.value
                guard let self else { return }
                self.renderer = renderer
                self.device = renderer.queue.device
                self.updateRendering()
            } catch {
                NSLog("Prelude edge light unavailable: %@", String(describing: error))
            }
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { super.init(coder: coder) }

    func configure(active: Bool, reduceMotion: Bool, pressed: Bool) {
        let now = CACurrentMediaTime()
        let changed = self.active != active || reduced != reduceMotion
        if changed {
            pressure = LightPressure()
            start = now
            preferredFramesPerSecond = 30
            self.pressed = false
        }
        if active && !reduceMotion && self.pressed != pressed {
            pressure.setPressed(pressed, at: now)
            preferredFramesPerSecond = 60
        }
        self.active = active
        self.reduced = reduceMotion
        self.pressed = pressed
        if changed { updateRendering() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        if let window {
            center.addObserver(self, selector: #selector(visibilityChanged(_:)),
                               name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        updateRendering()
    }

    @objc private func visibilityChanged(_ notification: Notification) {
        updateRendering()
    }

    override func layout() {
        super.layout()
        updateRendering()
    }

    // The soft gradients don't need a full Retina backing store.
    static func renderSize(for size: CGSize) -> CGSize {
        let scale = min(1, 1280 / max(1, size.width, size.height))
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    private func updateRendering() {
        guard active, renderer != nil, window?.isVisible == true, !bounds.isEmpty else {
            isPaused = true
            return
        }
        let size = Self.renderSize(for: bounds.size)
        if drawableSize != size { drawableSize = size }
        isPaused = reduced
        if reduced { draw() }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard active, let renderer, let buffer = renderer.queue.makeCommandBuffer(),
              let drawable = currentDrawable else { return }
        let now = CACurrentMediaTime()
        let hit = reduced ? 0 : pressure.value(at: now)
        if preferredFramesPerSecond != 30 && !pressure.isChanging(at: now) {
            preferredFramesPerSecond = 30
        }
        let time = reduced ? 1.1 : 1.1 + now - start
        renderer.encode(into: buffer, target: drawable.texture, time: Float(time), pressure: hit)
        buffer.present(drawable)
        buffer.commit()
    }
}
