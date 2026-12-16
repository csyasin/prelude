import AppKit
import PreludeCore

enum IslandIcon {
    case symbol(String)
    case application(NSImage)

    /// Resolve once per configuration, outside the view's animation and key events.
    @MainActor
    static func resolve(_ config: Configuration) -> [String: IslandIcon] {
        var icons: [String: IslandIcon] = [:]
        var applications: [ApplicationTarget: NSImage] = [:]
        for node in config.nodesByPath.values {
            if let name = node.iconName, NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
                icons[node.id] = .symbol(name)
            } else if let script = node.binding?.action, let target = ApplicationTarget(script: script),
                      let image = applications[target] ?? applicationIcon(for: target) {
                applications[target] = image
                icons[node.id] = .application(image)
            }
        }
        return icons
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
