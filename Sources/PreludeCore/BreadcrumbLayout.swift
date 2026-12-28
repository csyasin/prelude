import AppKit

public struct BreadcrumbLayout {
    public let labels: [String]
    public let omittedCount: Int
    public static let separatorWidth: CGFloat = 6
    public static let separatorSpacing: CGFloat = 8

    /// The last label is always semibold. Hiding an ancestor therefore removes
    /// exactly its regular width plus one separator, without remeasuring a suffix.
    struct Measurement {
        private static let gap = separatorWidth + separatorSpacing * 2
        private static let ellipsis = measure("…", weight: .regular)
        private let labels: [String]
        private let widths: [CGFloat]
        let width: CGFloat

        init(_ labels: [String]) {
            self.labels = labels
            widths = labels.indices.map {
                Self.measure(labels[$0], weight: $0 == labels.count - 1 ? .semibold : .regular)
            }
            width = labels.isEmpty ? 0 : widths.reduce(2, +) + CGFloat(labels.count - 1) * Self.gap
        }

        private static func measure(_ label: String, weight: NSFont.Weight) -> CGFloat {
            let font = NSFont.systemFont(ofSize: 12, weight: weight)
            return ceil((label as NSString).size(withAttributes: [.font: font]).width)
        }

        func fit(availableWidth: CGFloat) -> BreadcrumbLayout {
            guard labels.count > 1, width > availableWidth else {
                return BreadcrumbLayout(labels: labels, omittedCount: 0)
            }
            var remaining = width + Self.ellipsis + Self.gap
            var start = 0
            while start < labels.count - 1 && remaining > availableWidth {
                remaining -= widths[start] + Self.gap
                start += 1
            }
            return BreadcrumbLayout(labels: Array(labels[start...]), omittedCount: start)
        }
    }

    public static func fit(labels: [String], availableWidth: CGFloat) -> BreadcrumbLayout {
        Measurement(labels).fit(availableWidth: availableWidth)
    }
}
