import Foundation
import Metal

/// Immutable after setup. The same pipeline serves every activation and display.
final class AuroraRenderer: Sendable {
    let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private static let segmentsPerEdge: UInt32 = 128

    static let shared = Task.detached(priority: .userInitiated) {
        try AuroraRenderer()
    }

    private init() throws {
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        guard let url = bundle.url(forResource: "Aurora", withExtension: "metal") else {
            throw CocoaError(.fileNoSuchFile)
        }
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw RenderError.noDevice
        }
        self.queue = queue
        let library = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "auroraVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "auroraFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    private enum RenderError: Error { case noDevice }

    func encode(into buffer: MTLCommandBuffer, target: MTLTexture, time: Float, pressure: Float) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        var frame = SIMD4(Float(target.width), Float(target.height), time, pressure)
        var segments = Self.segmentsPerEdge
        encoder.setVertexBytes(&frame, length: MemoryLayout.size(ofValue: frame), index: 0)
        encoder.setFragmentBytes(&frame, length: MemoryLayout.size(ofValue: frame), index: 0)
        encoder.setVertexBytes(&segments, length: MemoryLayout.size(ofValue: segments), index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * (4 * Int(segments) + 1))
        encoder.endEncoding()
    }
}
