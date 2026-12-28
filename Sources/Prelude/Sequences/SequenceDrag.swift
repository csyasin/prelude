import Foundation
import PreludeCore

/// Resolve the dragged ID once per frame. Preview offsets and the final
/// insertion point must agree even when the pointer goes past either end.
struct SequenceDrag {
    let start: Int
    let end: Int
    private let distance: CGFloat
    private let rowHeight: CGFloat

    init?(items: [SequenceEntry], id: UUID, distance: CGFloat, rowHeight: CGFloat) {
        guard let start = items.firstIndex(where: { $0.id == id }) else { return nil }
        self.start = start
        self.distance = distance
        self.rowHeight = rowHeight
        end = min(items.count - 1, max(0, start + Int((distance / rowHeight).rounded())))
    }

    var destination: Int { end > start ? end + 1 : end }

    func offset(for index: Int) -> CGFloat {
        if index == start { return distance }
        if start < index && index <= end { return -rowHeight }
        if end <= index && index < start { return rowHeight }
        return 0
    }
}
