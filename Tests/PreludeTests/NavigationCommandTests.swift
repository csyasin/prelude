import AppKit
import Carbon
import XCTest
@testable import Prelude

final class NavigationCommandTests: XCTestCase {
    private func command(_ code: Int, _ text: String, flags: NSEvent.ModifierFlags = [],
                         leader: Leader = Leader(), continuous: ShortcutModifier = .control,
                         repeatKey: Bool = false) throws -> NavigationCommand? {
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: text,
            charactersIgnoringModifiers: text, isARepeat: repeatKey, keyCode: UInt16(code)))
        return event.navigationCommand(leader: leader, continuous: continuous, isBound: { _ in true })
    }

    func testSpecialKeysAndRepeatPolicy() throws {
        XCTAssertEqual(try command(kVK_ANSI_Comma, ",", flags: .command, continuous: .command), .preferences)
        XCTAssertEqual(try command(kVK_Escape, "", flags: .option), .dismiss)
        XCTAssertEqual(try command(kVK_Delete, "", repeatKey: true), .back)
        XCTAssertEqual(try command(kVK_ForwardDelete, ""), .back)
        XCTAssertNil(try command(kVK_Tab, "\t"))
        XCTAssertNil(try command(kVK_ANSI_A, "a", repeatKey: true))
        XCTAssertNil(try command(kVK_ANSI_A, "a", flags: .command))
        XCTAssertNil(try command(kVK_ANSI_A, "ab"))
    }

    func testLeaderChordAndContinuousExecution() throws {
        XCTAssertEqual(try command(kVK_Space, " ", flags: .control), .key(" ", keepOpen: true))
        XCTAssertNil(try command(kVK_Space, " ", flags: .control, continuous: .option))
        let leader = Leader(key: "x", modifiers: [.option, .command])
        XCTAssertNil(try command(kVK_ANSI_X, "x", flags: [.option, .command], leader: leader))
        XCTAssertEqual(try command(kVK_ANSI_A, "A", flags: [.option, .command], leader: leader),
                       .key("a", keepOpen: false))
        for modifier in ShortcutModifier.allCases {
            XCTAssertEqual(try command(kVK_ANSI_A, "A", flags: modifier.flag, continuous: modifier),
                           .key("a", keepOpen: true))
        }
        XCTAssertEqual(try command(kVK_ANSI_2, "@", flags: .shift, continuous: .shift),
                       .key("@", keepOpen: true))
    }
}
