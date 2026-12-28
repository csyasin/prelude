import XCTest
import PreludeCore
@testable import Prelude

final class SequenceDragTests: XCTestCase {
    func testDragPreviewAndInsertionStayAlignedAtBothEnds() throws {
        let items = (0..<4).map { _ in SequenceEntry() }
        let down = try XCTUnwrap(SequenceDrag(items: items, id: items[1].id, distance: 500, rowHeight: 52))
        XCTAssertEqual(items.indices.map(down.offset), [0, 500, -52, -52])
        XCTAssertEqual(down.destination, 4)
        let up = try XCTUnwrap(SequenceDrag(items: items, id: items[2].id, distance: -500, rowHeight: 52))
        XCTAssertEqual(items.indices.map(up.offset), [52, 52, -500, 0])
        XCTAssertEqual(up.destination, 0)
        let same = try XCTUnwrap(SequenceDrag(items: items, id: items[2].id, distance: -25, rowHeight: 52))
        XCTAssertEqual(same.start, same.end)
        XCTAssertNil(SequenceDrag(items: items, id: UUID(), distance: 0, rowHeight: 52))
    }
}
