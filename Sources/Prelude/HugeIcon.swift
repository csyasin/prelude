import AppKit
import SwiftUI
import PreludeCore

/// SVGs are decoded on demand. All colors (including hover) come from SwiftUI.
struct HugeIcon: View {
    let name: String
    let size: CGFloat

    init(_ name: String, size: CGFloat = 17) {
        self.name = name
        self.size = size
    }

    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 384
        return cache
    }()

    static func image(_ name: String) -> NSImage? {
        if let image = cache.object(forKey: name as NSString) { return image }
        guard let svg = HugeIcons.svg(name), let image = NSImage(data: svg) else { return nil }
        image.isTemplate = true
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    static func menuImage(_ name: String) -> NSImage? {
        let image = image(name)?.copy() as? NSImage
        image?.size = NSSize(width: 17, height: 17)
        return image
    }

    var body: some View {
        Group {
            if let image = Self.image(name) {
                Image(nsImage: image).renderingMode(.template).resizable()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension ToastKind {
    var iconName: String {
        switch self {
        case .success: "tick-02"
        case .error: "cancel-01"
        case .warning: "alert-02"
        case .info: "information-circle"
        }
    }
}
