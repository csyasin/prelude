import AppKit
import SwiftUI
import PreludeCore

enum IslandIcon {
    case symbol(String)
    case application(NSImage)

    /// Shared by the runtime and editable drafts. Cache application lookups until the configuration changes.
    @MainActor
    final class Resolver {
        private var applications: [ApplicationTarget: NSImage?] = [:]

        func resolve(symbol: String?, script: String?) -> IslandIcon? {
            if let symbol, !symbol.isEmpty, NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil {
                return .symbol(symbol)
            }
            guard let script, let target = ApplicationTarget(script: script) else { return nil }
            if let cached = applications[target] { return cached.map(IslandIcon.application) }
            let image = applicationIcon(for: target)
            applications.updateValue(image, forKey: target)
            return image.map(IslandIcon.application)
        }

        func resolve(_ config: Configuration) -> [String: IslandIcon] {
            var icons: [String: IslandIcon] = [:]
            for node in config.nodesByPath.values {
                icons[node.id] = resolve(symbol: node.iconName, script: node.binding?.action)
            }
            return icons
        }
    }

    @MainActor
    private static func applicationIcon(for target: ApplicationTarget) -> NSImage? {
        let workspace = NSWorkspace.shared
        let url: URL?
        switch target {
        case .bundleID(let id):
            url = workspace.urlForApplication(withBundleIdentifier: id)
        case .scheme(let scheme):
            url = URL(string: scheme + "://open").flatMap { workspace.urlForApplication(toOpen: $0) }
        case .path(let path):
            url = URL(fileURLWithPath: path)
        case .name(let name):
            let file = name.lowercased().hasSuffix(".app") ? name : name + ".app"
            let roots = [NSHomeDirectory() + "/Applications", "/Applications", "/System/Applications",
                         "/Applications/Utilities", "/System/Applications/Utilities", "/System/Library/CoreServices"]
            url = workspace.runningApplications.compactMap(\.bundleURL).first {
                $0.lastPathComponent.caseInsensitiveCompare(file) == .orderedSame
            } ?? roots.lazy.map { URL(fileURLWithPath: $0).appendingPathComponent(file) }.first {
                FileManager.default.fileExists(atPath: $0.path)
            }
        }
        guard let app = url?.resolvingSymlinksInPath(),
              (try? app.resourceValues(forKeys: [.isApplicationKey]))?.isApplication == true else { return nil }
        return workspace.icon(forFile: app.path)
    }
}

struct ShortcutIcon: View {
    let icon: IslandIcon
    let tint: IconTint
    let size: CGFloat

    var body: some View {
        let color = Color(iconHex: tint.hex)
        let shape = RoundedRectangle(cornerRadius: size * 10 / 34)
        switch icon {
        case .application(let image):
            Image(nsImage: image)
                .resizable().scaledToFit()
                .frame(width: size, height: size)
                .background(color.opacity(tint.isCustom ? 0.22 : 0), in: shape)
        case .symbol(let name):
            color.frame(width: size, height: size)
                .mask {
                    Image(systemName: name)
                        .font(.system(size: size * 15 / 34, weight: .semibold))
                        .symbolRenderingMode(.monochrome)
                }
                .background(color.relativeLuminance < 0.14 ? Color.white.opacity(0.68) : color.opacity(0.16),
                            in: shape)
        }
    }
}
