import AppKit
import SwiftUI

extension Color {
    /// Input is normalized by PreludeRC before it reaches the view.
    init(iconHex: String) {
        let rgb = UInt32(iconHex, radix: 16) ?? 0xFFFFFF
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, opacity: 1)
    }

    var relativeLuminance: Double {
        guard let rgb = NSColor(self).usingColorSpace(.sRGB) else { return 1 }
        func linear(_ value: CGFloat) -> Double {
            let v = Double(value)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb.redComponent)
            + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
    }
}
