import Metal
import XCTest
@testable import Prelude

final class AuroraRendererTests: XCTestCase {
    func testContinuousPerimeterAndTransparentInterior() async throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "Requires a Metal device")
        let renderer = try await AuroraRenderer.shared.value
        let w = 800, h = 500
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                    width: w, height: h, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        let texture = try XCTUnwrap(renderer.queue.device.makeTexture(descriptor: descriptor))

        func frame(time: Float, pressure: Float) throws -> [UInt32] {
            let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
            renderer.encode(into: buffer, target: texture, time: time, pressure: pressure)
            buffer.commit()
            buffer.waitUntilCompleted()
            XCTAssertEqual(buffer.status, .completed)
            var pixels = [UInt32](repeating: 0, count: w * h)
            texture.getBytes(&pixels, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            return pixels
        }

        let idle = try frame(time: 1.1, pressure: 0)
        let pressed = try frame(time: 1.1, pressure: 1)
        let moved = try frame(time: 3.9, pressure: 0)
        for pixels in [idle, pressed, moved] {
            for x in 0..<w {
                XCTAssertGreaterThan(pixels[x] >> 24, 90)
                XCTAssertGreaterThan(pixels[(h-1)*w+x] >> 24, 90)
            }
            for y in 0..<h {
                XCTAssertGreaterThan(pixels[y*w] >> 24, 90)
                XCTAssertGreaterThan(pixels[y*w+w-1] >> 24, 90)
            }
            XCTAssertTrue(pixels[(h/2*w+w/4)..<(h/2*w+3*w/4)].allSatisfy { $0 == 0 })
        }
        func coverage(_ pixels: [UInt32]) -> Int {
            pixels.reduce(0) { $0 + Int($1 >> 24) }
        }
        XCTAssertGreaterThan(coverage(pressed), coverage(idle))
        XCTAssertFalse(idle == moved)
    }
}
