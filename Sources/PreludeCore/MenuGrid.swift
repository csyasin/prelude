import AppKit

/// Both panels fill columns from top to bottom. Prefer the fewest columns
/// that fit at full size. Only a very dense menu on a small display scales down.
public struct MenuGrid {
    public static let columnGap: CGFloat = 36
    public static let rowHeight: CGFloat = 46
    public static let iconSize: CGFloat = 34
    public static let labelSize: CGFloat = 15
    public static let keyWidth: CGFloat = 30
    public static let minimumColumnWidth: CGFloat = 150

    public let columns: [[KeyNode]]
    public let scale: CGFloat
    public var rowCount: Int { columns.first?.count ?? 0 }
    public var height: CGFloat { CGFloat(rowCount) * Self.rowHeight * scale }

    init(options: [KeyNode], minimumColumns: Int, available: CGSize) {
        guard !options.isEmpty else {
            columns = []
            scale = 1
            return
        }
        var rows = options.count
        var best: CGFloat = 0
        for count in minimumColumns...options.count {
            let candidate = (options.count + count - 1) / count
            let width = Self.width(columns: count, columnWidth: Self.minimumColumnWidth)
            let height = CGFloat(candidate) * Self.rowHeight
            let fit = min(1, available.width / width, available.height / height)
            if fit > best {
                best = fit
                rows = candidate
            }
            if best == 1 { break }
        }
        scale = best
        columns = rows == options.count ? [options] : stride(from: 0, to: options.count, by: rows).map {
            Array(options[$0..<min($0 + rows, options.count)])
        }
    }

    static func preferredColumnWidth(_ options: [KeyNode]) -> CGFloat {
        let font = NSFont.systemFont(ofSize: Self.labelSize, weight: .medium)
        return options.reduce(CGFloat.zero) { result, node in
            let label = (node.label as NSString).size(withAttributes: [.font: font]).width
            // Icon, 10pt label gap, optional group count, and 14pt before the key.
            let controls = Self.iconSize + 10 + (node.binding == nil ? 34 : 0) + 14 + Self.keyWidth
            return max(result, ceil(label) + controls)
        }
    }

    private static func width(columns: Int, columnWidth: CGFloat) -> CGFloat {
        CGFloat(columns) * columnWidth + CGFloat(columns - 1) * columnGap
    }

    func preferredWidth(column: CGFloat) -> CGFloat {
        Self.width(columns: max(1, columns.count), columnWidth: column)
    }
}
