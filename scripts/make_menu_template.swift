import AppKit

guard CommandLine.arguments.count == 2 else {
    fputs("usage: swift scripts/make_menu_template.swift <output.png>\n", stderr)
    exit(2)
}

// Give the wing more clearance and the forked tail more weight at 20 pt.
let c = CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8,
                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
c.translateBy(x: 0, y: 40)
c.setFillColor(gray: 0, alpha: 1)
c.scaleBy(x: 1, y: -1)
c.move(to: point(8, 3))
c.addCurve(to: point(30, 12), control1: point(12, 7.5), control2: point(22, 10))
c.addCurve(to: point(35, 10), control1: point(32, 10), control2: point(33, 9.5))
c.addLine(to: point(39, 10.5))
c.addCurve(to: point(32, 16), control1: point(36, 11.5), control2: point(34, 13))
c.addCurve(to: point(3, 37), control1: point(25, 29), control2: point(17, 25))
c.addQuadCurve(to: point(17, 24), control: point(9, 29))
c.addQuadCurve(to: point(1, 32), control: point(10, 26))
c.addCurve(to: point(32, 14), control1: point(15, 18), control2: point(24, 23))
c.addCurve(to: point(8, 3), control1: point(23, 21), control2: point(10, 18))
c.fillPath()

let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
let data = rep.representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
