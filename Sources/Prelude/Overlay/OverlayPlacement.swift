import Foundation
import PreludeCore

struct IslandScreenMetrics: Equatable {
    static let standardWidth: CGFloat = 648
    static let standardBandHeight: CGFloat = 32
    let notchWidth: CGFloat
    let notchDepth: CGFloat
    let maximumWidth: CGFloat
    var hasNotch = false
    var availableRowsHeight = CGFloat.greatestFiniteMagnitude

    var bandHeight: CGFloat { hasNotch ? notchDepth : Self.standardBandHeight }
    static let fallback = IslandScreenMetrics(notchWidth: 96, notchDepth: 12, maximumWidth: 560)
}

/// Size the transparent host once per activation. Keep ordinary groups at
/// their familiar width, leaving room for the largest level on this screen.
struct OverlayPlacement {
    let frame: CGRect
    let metrics: IslandScreenMetrics

    init(screen: CGRect, topInset: CGFloat, left: CGRect, right: CGRect, largestGroupSize: Int = 0) {
        let gap = max(0, right.minX - left.maxX)
        let hasNotch = topInset > 0 && !left.isEmpty && !right.isEmpty && gap > 40
        let center = hasNotch ? (left.maxX + right.minX) / 2 : screen.midX
        let band = hasNotch ? topInset : IslandScreenMetrics.standardBandHeight
        let chrome = band + IslandMenuLayout.menuGap + IslandMenuLayout.bottomInset + 24
        let desiredHeight = chrome + IslandMenuLayout.preferredRowsHeight(for: largestGroupSize)
        let usualHeight = min(640, max(374, screen.height * 0.64))
        let height = min(screen.height, max(usualHeight, desiredHeight))
        let availableWidth = max(0, 2 * min(center - screen.minX, screen.maxX - center) - 24)
        let horizontalMargin: CGFloat = 32
        let standardWidth = IslandScreenMetrics.standardWidth + horizontalMargin
        let width = desiredHeight > screen.height ? availableWidth : min(standardWidth, availableWidth)
        frame = CGRect(x: center - width / 2, y: screen.maxY - height, width: width, height: height)
        metrics = IslandScreenMetrics(notchWidth: hasNotch ? gap : 96, notchDepth: hasNotch ? topInset : 12,
                                      maximumWidth: max(0, width - horizontalMargin), hasNotch: hasNotch,
                                      availableRowsHeight: max(0, height - chrome))
    }
}
