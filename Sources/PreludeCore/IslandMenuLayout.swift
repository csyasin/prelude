import Foundation

public struct IslandMenuLayout {
    public let grid: MenuGrid
    public var columns: [[KeyNode]] { grid.columns }
    public let width: CGFloat
    public var rowCount: Int { grid.rowCount }
    public let centerGap: CGFloat
    public let sideWidth: CGFloat
    public let breadcrumbs: BreadcrumbLayout

    public static let sideInset: CGFloat = 34
    public static let menuGap: CGFloat = 4
    public static let bottomInset: CGFloat = sideInset - 14 - (MenuGrid.rowHeight - MenuGrid.iconSize) / 2

    private static func minimumColumns(for count: Int) -> Int { count > 6 ? 2 : 1 }

    public static func preferredRowsHeight(for count: Int) -> CGFloat {
        let columns = minimumColumns(for: count)
        return CGFloat((count + columns - 1) / columns) * MenuGrid.rowHeight
    }

    public init(options: [KeyNode], notchWidth: CGFloat, maximumWidth: CGFloat, route: [String] = [],
                availableRowsHeight: CGFloat = .greatestFiniteMagnitude) {
        grid = MenuGrid(options: options, minimumColumns: Self.minimumColumns(for: options.count),
                        available: CGSize(width: maximumWidth - 2 * Self.sideInset, height: availableRowsHeight))
        let minimum = grid.columns.count <= 1 ? 240 : MenuGrid.minimumColumnWidth
        let columnWidth = max(minimum, MenuGrid.preferredColumnWidth(options))
        let rowsWidth = 2 * Self.sideInset + grid.preferredWidth(column: columnWidth)

        // Keep equal space on either side even at the root. The extra clearance
        // protects the text during the 5pt invalid-key shake.
        centerGap = notchWidth + 20
        let path = BreadcrumbLayout.Measurement(route)
        let side = max(64, path.width)
        let bandWidth = centerGap + 2 * (Self.sideInset + side)
        let rounded = ceil(max(rowsWidth, bandWidth) / 8) * 8
        width = max(notchWidth, min(rounded, maximumWidth))
        sideWidth = max(0, (width - centerGap) / 2 - Self.sideInset)
        breadcrumbs = path.fit(availableWidth: sideWidth)
    }
}
