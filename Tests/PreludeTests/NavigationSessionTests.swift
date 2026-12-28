import XCTest
import PreludeCore
@testable import Prelude

final class NavigationSessionTests: XCTestCase {
    private let sample = """
    a 应用
        s 设置
            <space> 启动 : echo hello
        x 其他 : true
    """

    @MainActor
    func testImmediateModeKeepsLastGroupDuringActionsAndClose() throws {
        let config = try Configuration.parse(sample)
        let session = NavigationSession()
        session.begin(delay: .zero)
        XCTAssertTrue(session.presented)
        XCTAssertNil(session.press("a", in: config))
        XCTAssertEqual(session.path, ["a"])
        XCTAssertEqual(session.direction, .forward)
        session.begin(delay: .seconds(1))
        XCTAssertEqual(session.path, ["a"])
        XCTAssertTrue(session.presented)
        XCTAssertNil(session.press("?", in: config))
        XCTAssertEqual(session.invalidCount, 1)
        for _ in 0..<3 {
            XCTAssertEqual(session.press("x", in: config), config.bindings[1])
            XCTAssertEqual(session.path, ["a"])
        }
        session.end()
        XCTAssertFalse(session.active)
        XCTAssertEqual(session.path, ["a"])
        XCTAssertNil(session.press("x", in: config))
        let previous = session.id
        session.begin(delay: .zero)
        XCTAssertNotEqual(session.id, previous)
        XCTAssertEqual(session.path, [])
        XCTAssertNil(session.direction)
    }

    @MainActor
    func testDelayedRevealUsesLatestGroupAndPreservesRoute() async throws {
        let config = try Configuration.parse(sample)
        let session = NavigationSession()
        let revealed = expectation(description: "Reveal once after the last group change")
        let delay = Duration.milliseconds(60)
        var revealTime: ContinuousClock.Instant?
        session.onReveal = {
            revealTime = .now
            revealed.fulfill()
        }
        session.begin(delay: delay)
        XCTAssertTrue(session.waiting)
        XCTAssertNil(session.press("a", in: config))
        XCTAssertNil(session.press("s", in: config))
        session.back()
        let lastMove = ContinuousClock.now
        XCTAssertNil(session.press("s", in: config))
        XCTAssertEqual(session.press(" ", in: config), config.bindings.first)
        XCTAssertNil(session.press("?", in: config))
        XCTAssertNil(session.direction)
        await fulfillment(of: [revealed], timeout: 3)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(revealTime), lastMove + delay)
        XCTAssertEqual(session.path, ["a", "s"])
        XCTAssertTrue(session.presented)
        session.back()
        XCTAssertEqual(session.path, ["a"])
        XCTAssertEqual(session.direction, .back)
        XCTAssertTrue(session.presented)
        session.end()
    }

    @MainActor
    func testCancelledRevealCannotInterruptNewSession() async throws {
        let session = NavigationSession()
        var reveals = 0
        session.onReveal = { reveals += 1 }
        session.begin(delay: .milliseconds(10))
        session.end()
        session.begin(delay: .seconds(60))
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(session.waiting)
        XCTAssertEqual(reveals, 0)
        session.end()
    }

    @MainActor
    func testOverlappingKeysReleaseIndependentlyAndResetOnDismiss() {
        let session = NavigationSession()
        session.begin(delay: .zero)
        session.setHeld(0, down: true)
        session.setHeld(1, down: true)
        session.setHeld(0, down: false)
        XCTAssertTrue(session.keyPressed)
        session.setHeld(1, down: false)
        XCTAssertFalse(session.keyPressed)
        session.setHeld(2, down: true)
        session.end()
        XCTAssertFalse(session.keyPressed)
    }
}
