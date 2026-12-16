import XCTest
@testable import PreludeCore

final class IslandMenuLayoutTests: XCTestCase {
    private func layout(_ count: Int, label: String = "10%", cap: CGFloat = 648) throws -> IslandMenuLayout {
        let source = "abcdefghijk".prefix(count).map { "\($0) - \(label) : true" }.joined(separator: "\n")
        return IslandMenuLayout(options: try Configuration.parse(source).tree,
                                notchWidth: 184, maximumWidth: cap)
    }

    func testColumnBreakAndKeyOrder() throws {
        XCTAssertEqual(try layout(6).columns.map(\.count), [6])
        XCTAssertEqual(try layout(7).columns.map(\.count), [4, 3])
        let menu = try layout(11)
        XCTAssertEqual(menu.rowCount, 6)
        XCTAssertEqual(menu.columns.flatMap { $0 }.map(\.key).joined(), "abcdefghijk")
    }

    func testWidthFollowsContentWithinScreenBounds() throws {
        let compact = try layout(11)
        let longer = try layout(8, label: "Window Management")
        XCTAssertLessThan(compact.width, longer.width)
        XCTAssertLessThanOrEqual(compact.width, 408)
        XCTAssertEqual(try layout(8, label: String(repeating: "长", count: 60), cap: 480).width, 480)
    }

    func testRootReservesBothSidesAndHasNoPath() {
        let root = IslandMenuLayout(options: [], notchWidth: 184, maximumWidth: 648)
        XCTAssertTrue(root.breadcrumbs.labels.isEmpty)
        XCTAssertGreaterThanOrEqual(root.sideWidth, 64)
        XCTAssertGreaterThan(root.centerGap, 184)
        XCTAssertEqual(2 * (root.sideWidth + IslandMenuLayout.sideInset) + root.centerGap, root.width)
    }

    func testSpaceKeycapGetsRoomForItsFullLabel() throws {
        let space = try Configuration.parse("<space> - Clipboard History : true").tree
        let letter = try Configuration.parse("c - Clipboard History : true").tree
        XCTAssertGreaterThan(IslandMenuLayout.preferredColumnWidth(space),
                             IslandMenuLayout.preferredColumnWidth(letter))
    }

    func testSymmetricWingsFitRouteAndKeepLastGroupWhenCapped() {
        let route = ["System", "Volume"]
        let menu = IslandMenuLayout(options: [], notchWidth: 206, maximumWidth: 648, route: route)
        XCTAssertEqual(menu.breadcrumbs.labels, route)
        XCTAssertEqual(menu.centerGap, 226)
        XCTAssertEqual(menu.width / 2 - IslandMenuLayout.sideInset - menu.sideWidth, 113)
        let deep = IslandMenuLayout(options: [], notchWidth: 206, maximumWidth: 480,
                                    route: [String(repeating: "上一级", count: 10)] + route)
        XCTAssertEqual(deep.width, 480)
        XCTAssertGreaterThan(deep.breadcrumbs.omittedCount, 0)
        XCTAssertEqual(deep.breadcrumbs.labels.last, "Volume")
        XCTAssertEqual(deep.sideWidth, (480 - 226) / 2 - IslandMenuLayout.sideInset)
    }

    func testExternalScreenDoesNotReserveFakeCameraWidth() {
        let menu = IslandMenuLayout(options: [], notchWidth: 0, maximumWidth: 648, route: ["System", "Volume"])
        XCTAssertEqual(menu.centerGap, 20)
        XCTAssertEqual(menu.breadcrumbs.labels, ["System", "Volume"])
        XCTAssertLessThan(menu.width, 400)
    }
}
