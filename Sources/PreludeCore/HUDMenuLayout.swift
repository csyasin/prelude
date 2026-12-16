import Foundation

public struct HUDMenuLayout {
    public static let inset: CGFloat = 18
    public static let bottomInset = inset - (IslandMenuLayout.rowHeight - IslandMenuLayout.iconSize) / 2
    public static let headerHeight: CGFloat = 16
    public static let spacing: CGFloat = 8

    public let columns: [[KeyNode]]
    public let width: CGFloat
    public let breadcrumbs: BreadcrumbLayout

    public init(options: [KeyNode], route: [String], available: CGSize) {
        let chrome = Self.inset + Self.headerHeight + Self.spacing + Self.bottomInset
        let capacity = max(1, Int((available.height - chrome) / IslandMenuLayout.rowHeight))
        let count = max(1, (options.count + capacity - 1) / capacity)
        let rows = max(1, (options.count + count - 1) / count)
        columns = stride(from: 0, to: options.count, by: rows).map {
            Array(options[$0..<min($0 + rows, options.count)])
        }
        let column = min(324, max(244, IslandMenuLayout.preferredColumnWidth(options)))
        let gaps = CGFloat(max(0, columns.count - 1)) * IslandMenuLayout.columnGap
        let preferred = 2 * Self.inset + CGFloat(max(1, columns.count)) * column + gaps
        width = min(preferred, max(0, available.width))
        // Allow 64pt for PRELUDE plus a gap before the right-aligned path.
        breadcrumbs = BreadcrumbLayout.fit(labels: route, availableWidth: max(0, width - 2 * Self.inset - 80))
    }
}
