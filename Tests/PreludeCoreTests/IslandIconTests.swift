import XCTest
@testable import PreludeCore

final class IslandIconTests: XCTestCase {
    func testOptionalIconAndColorOnGroupsAndActions() throws {
        let config = try Configuration.parse("""
        @ s - System [gearshape.fill #12aBcD]
        e - Empty Trash [trash.fill] : echo '#FFCC00: text [test]'\u{20}\u{20}
        @@ b - Brightness [#fa0]
        1 - 10% : true
        @ s
        l - Lock Screen [#FF5533] : true
        @@ b
        2 - 20% [sun.min.fill #0Cf] : true
        """)
        let system = try XCTUnwrap(config.nodesByPath[["s"]])
        XCTAssertEqual(system.label, "System")
        XCTAssertEqual(system.iconName, "gearshape.fill")
        XCTAssertEqual(system.colorHex, "12ABCD")
        let trash = try XCTUnwrap(config.nodesByPath[["s", "e"]])
        XCTAssertEqual(trash.binding?.label, "Empty Trash")
        XCTAssertEqual(trash.binding?.action, "echo '#FFCC00: text [test]'  ")
        XCTAssertEqual(trash.iconName, "trash.fill")
        XCTAssertNil(trash.colorHex)
        XCTAssertEqual(config.nodesByPath[["s","b"]]?.colorHex, "FFAA00")
        XCTAssertEqual(config.nodesByPath[["s","l"]]?.colorHex, "FF5533")
        XCTAssertNil(config.nodesByPath[["s","l"]]?.iconName)
        XCTAssertNil(config.nodesByPath[["s","b","1"]]?.colorHex)
        XCTAssertEqual(config.nodesByPath[["s","b","2"]]?.colorHex, "00CCFF")
        XCTAssertEqual(config.nodesByPath[["s","b","2"]]?.iconName, "sun.min.fill")
    }

    func testInvalidMetadataReportsLine() {
        for suffix in ["[]", "[#12]", "[#ff008g]", "[trash.fill red]", "[bolt #12345]", "[#fff #abc]"] {
            XCTAssertThrowsError(try Configuration.parse("# test\na - Action \(suffix) : true")) {
                XCTAssertTrue($0.localizedDescription.contains("第 2 行"))
            }
        }
    }

    func testLiteralApplicationTargets() {
        XCTAssertEqual(ApplicationTarget(script: #"open -b "com.apple.finder""#), .bundleID("com.apple.finder"))
        XCTAssertEqual(ApplicationTarget(script: "/usr/bin/open -g -a 'Google Chrome'"), .name("Google Chrome"))
        XCTAssertEqual(ApplicationTarget(script: #"open -a Visual\ Studio\ Code"#), .name("Visual Studio Code"))
        XCTAssertEqual(ApplicationTarget(script: #"open "/Applications/Test App.app""#), .path("/Applications/Test App.app"))
        XCTAssertEqual(ApplicationTarget(script: #"open -g "lunera://open""#), .scheme("lunera"))
        for script in ["open ~/Downloads", "open https://open", "open -g raycast://extensions/example",
                       "open -a $APP", "open -a Finder && echo done", "echo open -b com.apple.finder"] {
            XCTAssertNil(ApplicationTarget(script: script), script)
        }
    }
}
