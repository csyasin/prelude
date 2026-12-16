import AppKit

// Render the swallow directly at each iconset size. Coordinates are in a
// 760-unit square with the origin at the top left.
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func color(_ rgb: Int) -> CGColor {
    let channels = [16, 8, 0].map { CGFloat((rgb >> $0) & 255) / 255 }
    return CGColor(srgbRed: channels[0], green: channels[1], blue: channels[2], alpha: 1)
}

func render(_ size: Int, foregroundOnly: Bool = false) throws -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 800
    c.translateBy(x: 20 * scale, y: 780 * scale)
    c.scaleBy(x: scale, y: -scale)
    func paint(_ colors: [Int], _ start: CGPoint, _ end: CGPoint) {
        c.saveGState()
        c.clip()
        let gradient = CGGradient(colorsSpace: space, colors: colors.map(color) as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: start, end: end,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    if !foregroundOnly {
        // Static fallback for macOS versions without layered app icons.
        c.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 760, height: 760),
                         cornerWidth: 178, cornerHeight: 178, transform: nil))
        paint([0xffffff, 0xeaf0ff, 0xdbe2f8], point(180, 0), point(580, 760))
    }

    // Far tail, then the near tail and breast.
    c.move(to: point(69, 583))
    c.addCurve(to: point(600, 306), control1: point(289, 370), control2: point(449, 435))
    c.addCurve(to: point(69, 583), control1: point(442, 491), control2: point(358, 397))
    paint([0xffac31, 0xf74a31, 0xb62038, 0xf74a31], point(77, 584), point(570, 300))

    c.move(to: point(99, 664))
    c.addCurve(to: point(600, 306), control1: point(306, 405), control2: point(481, 433))
    c.addCurve(to: point(99, 664), control1: point(481, 540), control2: point(331, 450))
    paint([0xffe178, 0xffac31, 0xff731e, 0xf74a31, 0xe72649], point(120, 650), point(600, 330))

    // Head and beak sit behind the folded leading edge.
    c.move(to: point(524, 271))
    c.addCurve(to: point(634, 230), control1: point(590, 219), control2: point(613, 219))
    c.addLine(to: point(684, 234))
    c.addCurve(to: point(591, 322), control1: point(645, 248), control2: point(620, 269))
    c.closePath()
    paint([0xffac31, 0xf74a31, 0xb62038], point(600, 219), point(600, 285))

    c.move(to: point(174, 97))
    c.addCurve(to: point(621, 272), control1: point(259, 187), control2: point(462, 266))
    c.addCurve(to: point(174, 97), control1: point(534, 403), control2: point(198, 400))
    paint([0xffe178, 0xffac31, 0xff731e, 0xf74a31, 0xe72649], point(194, 136), point(579, 360))

    let bitmap = NSBitmapImageRep(cgImage: c.makeImage()!)
    return bitmap.representation(using: .png, properties: [:])!
}

let assets = URL(fileURLWithPath: "Assets")
let iconset = assets.appendingPathComponent("Prelude.iconset")
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(points)x\(points)\(suffix).png"
        let data = try render(points * scale)
        try data.write(to: iconset.appendingPathComponent(name))
        if points * scale == 1024 { try data.write(to: assets.appendingPathComponent("Prelude.png")) }
    }
}
try render(1024, foregroundOnly: true).write(to: assets.appendingPathComponent("Prelude.icon/Assets/Swallow.png"))
