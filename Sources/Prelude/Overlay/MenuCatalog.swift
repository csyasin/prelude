import AppKit
import PreludeCore

/// A new catalog replaces all derived state on a successful config reload.
/// Only visited groups resolve application icons and measure their labels.
@MainActor
final class MenuCatalog {
    let resolver = MenuIcon.Resolver()
    private let config: Configuration?
    private var pages: [[String]: MenuPage] = [:]

    init(_ config: Configuration? = nil) {
        self.config = config
    }

    func page(at path: [String]) -> MenuPage {
        if let page = pages[path] { return page }
        let options = path.isEmpty ? config?.tree : config?.nodesByPath[path]?.children
        let labels = path.indices.map { index in
            config?.nodesByPath[Array(path.prefix(index + 1))]?.label ?? path[index]
        }
        let page = MenuPage(options: options ?? [], labels: labels, resolver: resolver)
        pages[path] = page
        return page
    }
}

@MainActor
final class MenuPage {
    let labels: [String]
    let icons: [String: MenuIcon]
    private let options: [KeyNode]
    private var island: (IslandScreenMetrics, IslandMenuLayout)?
    private var hud: (CGSize, HUDMenuLayout)?

    init(options: [KeyNode], labels: [String], resolver: MenuIcon.Resolver) {
        self.options = options
        self.labels = labels
        var icons: [String: MenuIcon] = [:]
        for node in options {
            if let icon = resolver.resolve(name: node.iconName, script: node.binding?.action) {
                icons[node.key] = icon
            }
        }
        self.icons = icons
    }

    func islandLayout(for screen: IslandScreenMetrics) -> IslandMenuLayout {
        if let (previous, layout) = island, screen == previous { return layout }
        let fits = IslandMenuLayout.preferredRowsHeight(for: options.count) <= screen.availableRowsHeight
        let width = fits ? min(IslandScreenMetrics.standardWidth, screen.maximumWidth) : screen.maximumWidth
        let layout = IslandMenuLayout(options: options, notchWidth: screen.hasNotch ? screen.notchWidth : 0,
                                      maximumWidth: width, route: labels, availableRowsHeight: screen.availableRowsHeight)
        island = (screen, layout)
        return layout
    }

    func hudLayout(available: CGSize) -> HUDMenuLayout {
        if let (previous, layout) = hud, previous == available { return layout }
        let layout = HUDMenuLayout(options: options, route: labels, available: available)
        hud = (available, layout)
        return layout
    }
}
