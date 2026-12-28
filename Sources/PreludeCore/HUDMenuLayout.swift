import Foundation

public struct HUDMenuLayout {
    public static let inset: CGFloat = 18
    public static let bottomInset = inset - (MenuGrid.rowHeight - MenuGrid.iconSize) / 2
    public static let headerHeight: CGFloat = 16
    public static let spacing: CGFloat = 8

    public let grid: MenuGrid
    public var columns: [[KeyNode]] { grid.columns }
    public let width: CGFloat
    public let breadcrumbs: BreadcrumbLayout

    public init(options: [KeyNode], route: [String], available: CGSize) {
        let chrome = Self.inset + Self.headerHeight + Self.spacing + Self.bottomInset
        grid = MenuGrid(options: options, minimumColumns: 1,
                        available: CGSize(width: available.width - 2 * Self.inset, height: available.height - chrome))
        let column = min(324, max(244, MenuGrid.preferredColumnWidth(options)))
        let preferred = 2 * Self.inset + grid.preferredWidth(column: column)
        width = min(preferred, max(0, available.width))
        // Allow 64pt for PRELUDE plus a gap before the right-aligned path.
        breadcrumbs = BreadcrumbLayout.fit(labels: route, availableWidth: max(0, width - 2 * Self.inset - 80))
    }
}
