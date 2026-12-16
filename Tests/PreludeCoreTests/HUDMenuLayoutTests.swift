import XCTest
@testable import PreludeCore

final class HUDMenuLayoutTests: XCTestCase {
    private func options() throws -> [KeyNode] {
        try Configuration.parse("abcdefghijk".map { "\($0) - Action : true" }.joined(separator: "\n")).tree
    }

    func testNormalScreenKeepsAllLevelsInOneColumn() throws {
        let nodes = try options()
        let menu = HUDMenuLayout(options: nodes, route: ["System", "Volume"],
                                 available: CGSize(width: 1200, height: 700))
        XCTAssertEqual(menu.columns.map(\.count), [11])
        XCTAssertEqual(menu.breadcrumbs.labels, ["System", "Volume"])
        XCTAssertEqual(menu.width, 280)
    }

    func testShortDisplayBalancesColumnsInKeyOrder() throws {
        let menu = HUDMenuLayout(options: try options(), route: [], available: CGSize(width: 800, height: 440))
        XCTAssertEqual(menu.columns.map(\.count), [6, 5])
        XCTAssertEqual(menu.columns.flatMap { $0 }.map(\.key).joined(), "abcdefghijk")
        XCTAssertTrue(menu.breadcrumbs.labels.isEmpty)
        XCTAssertLessThanOrEqual(menu.width, 800)
    }

    func testSingleColumnUsesSpacePreviouslyReservedForHint() throws {
        let menu = HUDMenuLayout(options: try options(), route: [], available: CGSize(width: 800, height: 560))
        XCTAssertEqual(menu.columns.map(\.count), [11])
    }

    func testLongNamesAndPathAreBounded() throws {
        let long = String(repeating: "长", count: 50)
        let nodes = try Configuration.parse("<space> - \(long) : true").tree
        let menu = HUDMenuLayout(options: nodes, route: [long, "Volume"], available: CGSize(width: 300, height: 480))
        XCTAssertEqual(menu.width, 300)
        XCTAssertEqual(menu.breadcrumbs.omittedCount, 1)
        XCTAssertEqual(menu.breadcrumbs.labels, ["Volume"])
    }
}
