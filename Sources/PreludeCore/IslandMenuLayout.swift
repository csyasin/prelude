import AppKit

public struct IslandMenuLayout {
    public let columns: [[KeyNode]]
    public let width: CGFloat
    public var rowCount: Int { columns.first?.count ?? 0 }
    public let centerGap: CGFloat
    public let sideWidth: CGFloat
    public let breadcrumbs: BreadcrumbLayout

    public static let sideInset: CGFloat = 34
    public static let columnGap: CGFloat = 36
    public static let rowHeight: CGFloat = 46
    public static let iconSize: CGFloat = 34
    public static let labelSize: CGFloat = 15
    public static let keyWidth: CGFloat = 30

    static func preferredColumnWidth(_ options: [KeyNode]) -> CGFloat {
        let font = NSFont.systemFont(ofSize: Self.labelSize, weight: .medium)
        return options.reduce(CGFloat.zero) { result, node in
            let label = (node.label as NSString).size(withAttributes: [.font: font]).width
            // Icon, 10pt label gap, optional group count, and 14pt before the key.
            let keyWidth = node.key == " " ? 60 : Self.keyWidth
            let controls = Self.iconSize + 10 + (node.binding == nil ? 34 : 0) + 14 + keyWidth
            return max(result, ceil(label) + controls)
        }
    }

    public init(options: [KeyNode], notchWidth: CGFloat, maximumWidth: CGFloat, route: [String] = []) {
        if options.count > 6 {
            let split = (options.count + 1) / 2
            columns = [Array(options.prefix(split)), Array(options.dropFirst(split))]
        } else {
            columns = [options]
        }

        let longest = Self.preferredColumnWidth(options)
        let single = columns.count == 1
        let columnWidth = max(single ? 240 : 150, longest)
        let rowsWidth = 2 * Self.sideInset + (single ? columnWidth : 2 * columnWidth + Self.columnGap)

        // Keep equal space on either side even at the root. The extra clearance
        // protects the text during the 5pt invalid-key shake.
        centerGap = notchWidth + 20
        let side = max(64, BreadcrumbLayout.measuredWidth(route))
        let bandWidth = centerGap + 2 * (Self.sideInset + side)
        let rounded = ceil(max(rowsWidth, bandWidth) / 8) * 8
        width = max(notchWidth, min(rounded, maximumWidth))
        sideWidth = max(0, (width - centerGap) / 2 - Self.sideInset)
        breadcrumbs = BreadcrumbLayout.fit(labels: route, availableWidth: sideWidth)
    }
}
