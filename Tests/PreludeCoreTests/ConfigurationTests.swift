import XCTest
@testable import PreludeCore

final class ConfigurationTests: XCTestCase {
    func testContinuousExecutionKeepsTheCurrentGroupOnlyForActions() throws {
        let config = try Configuration.parse("""
        w 窗口
            r 调整大小
                = 放大 : true
                - 缩小 : true
            c 居中 : true
        """)
        var nav = Navigator()
        XCTAssertEqual(nav.press("w", config: config, keepLevelOnAction: true), .branch)
        XCTAssertEqual(nav.press("r", config: config, keepLevelOnAction: true), .branch)

        for key in ["=", "=", "-"] {
            let binding = config.bindings[key == "=" ? 0 : 1]
            XCTAssertEqual(nav.press(key, config: config, keepLevelOnAction: true), .action(binding))
            XCTAssertEqual(nav.path, ["w", "r"])
        }
        XCTAssertEqual(nav.press("x", config: config, keepLevelOnAction: true), .invalid)
        XCTAssertEqual(nav.path, ["w", "r"])
        nav.back()
        XCTAssertEqual(nav.path, ["w"])
        XCTAssertEqual(nav.press("c", config: config), .action(config.bindings[2]))
        XCTAssertEqual(nav.path, ["w", "c"])
    }

    func testContinuousExecutionAtRootDoesNotLatch() throws {
        let config = try Configuration.parse("<space> Root : true\nx Other : true")
        var nav = Navigator()
        XCTAssertEqual(nav.press(" ", config: config, keepLevelOnAction: true), .action(config.bindings[0]))
        XCTAssertTrue(nav.path.isEmpty)
        XCTAssertEqual(nav.press("x", config: config), .action(config.bindings[1]))
        XCTAssertEqual(nav.path, ["x"])
    }

    func testContinuousSpaceResolvesAtTheCurrentLevel() throws {
        let config = try Configuration.parse("""
        <space> Top : echo top
        s System
            <space> Volume
                <space> Full : echo full
                h Half : echo half
        """)
        var nav = Navigator()
        XCTAssertEqual(nav.press("s", config: config), .branch)
        XCTAssertEqual(nav.press(" ", config: config, keepLevelOnAction: true), .branch)
        for _ in 0..<3 {
            XCTAssertEqual(nav.press(" ", config: config, keepLevelOnAction: true), .action(config.bindings[1]))
            XCTAssertEqual(nav.path, ["s", " "])
        }
        XCTAssertEqual(nav.press("h", config: config), .action(config.bindings[2]))
    }

    func testSpaceActionsAndGroups() throws {
        let root = try Configuration.parse("<space> action : printf '<space>'")
        var nav = Navigator()
        XCTAssertEqual(nav.press(" ", config: root), .action(root.bindings[0]))
        XCTAssertEqual(root.bindings[0].action, "printf '<space>'")
        XCTAssertEqual(root.tree[0].keyDisplay, "␣")
        XCTAssertEqual(root.tree[0].keyAccessibilityLabel, "空格键")
        let groups = try Configuration.parse("<space> group\n    <space> child : true\n    x other : true")
        nav.reset()
        XCTAssertEqual(nav.press(" ", config: groups), .branch)
        XCTAssertEqual(nav.press(" ", config: groups), .action(groups.bindings[0]))
        nav.back()
        XCTAssertEqual(nav.press("x", config: groups), .action(groups.bindings[1]))
        for invalid in ["<space>x bad : true", "<Space> bad : true", "<tab>x bad : true", "<Tab> bad : true", "<space> one : true\n<space> two : true"] {
            XCTAssertThrowsError(try Configuration.parse(invalid))
        }
        XCTAssertEqual(try Configuration.parse("< less : true").tree[0].key, "<")
    }

    func testTabCannotBeBoundToGroupsOrActions() throws {
        XCTAssertFalse(SequenceKey.isValid("\t"))
        for input in ["<tab> Action : true", "<tab> Group\n    x Child : true", "a Group\n\t<tab> Child : true"] {
            XCTAssertThrowsError(try Configuration.parse(input))
        }
        let config = try Configuration.parse("a Group\n\tb Child : true")
        var nav = Navigator()
        XCTAssertEqual(nav.press("a", config: config), .branch)
        XCTAssertEqual(nav.press("\t", config: config), .invalid)
        XCTAssertEqual(nav.path, ["a"])
    }

    func testAtSignAsGroupAndAction() throws {
        let config = try Configuration.parse("@ Tools\n\t@ Mail : echo a@b")
        XCTAssertEqual(config.tree[0].keyDisplay, "@")
        XCTAssertEqual(config.bindings[0].sequence, ["@", "@"])
        XCTAssertEqual(config.bindings[0].action, "echo a@b")
        var nav = Navigator()
        XCTAssertEqual(nav.press("@", config: config), .branch)
        XCTAssertEqual(nav.press("@", config: config), .action(config.bindings[0]))
        XCTAssertThrowsError(try Configuration.parse("@ one : true\n@ two : true")) {
            XCTAssertTrue($0.localizedDescription.contains("同级按键 @ 重复"))
        }
    }

    private let sample = """
    # Applications
    a 应用
        s Safari : open -b com.apple.Safari
        t 终端
            n 脚本 : printf 'hello: #world'; echo "$HOME"
        f 访达 : open -b com.apple.finder
    """
    func testNestedGroupsAndDeclarationOrder() throws {
        let c = try Configuration.parse(sample)
        XCTAssertEqual(c.tree[0].flattened.map(\.key), ["a","s","t","n","f"])
        XCTAssertEqual(c.bindings.map(\.sequence), [["a","s"],["a","t","n"],["a","f"]])
        XCTAssertEqual(c.bindings[1].action, "printf 'hello: #world'; echo \"$HOME\"")
    }
    func testCommentsAndShellAreNotInterpreted() throws {
        let c = try Configuration.parse("""
        # comment : @ ignored
          # indented comment
        g 前往
            h GitHub : open https://github.com/a#section
            p 符号 : printf '# : @ -'; echo ${HOME:-/tmp} # shell comment
        """)
        XCTAssertEqual(c.bindings.count, 2)
        XCTAssertEqual(c.bindings[0].action, "open https://github.com/a#section")
        XCTAssertEqual(c.bindings[1].action, "printf '# : @ -'; echo ${HOME:-/tmp} # shell comment")
        XCTAssertEqual(try Configuration.parse("a spaces : printf x  ").bindings[0].action, "printf x  ")
    }
    func testDedentingReturnsToParentAndRoot() throws {
        let c = try Configuration.parse("""
        s 系统
            c 截屏
                a 截屏 : true
                b 另一个 : true
            p 设置 : true
        g 前往
            a 地址 : true
        x 根动作 : true
        """)
        XCTAssertEqual(c.bindings.map(\.sequence), [["s","c","a"],["s","c","b"],["s","p"],["g","a"],["x"]])
    }
    func testLineNumbersAndInvalidStructures() {
        for input in [
            "# comment\n    c skipped", "# comment\n@ : true", "# comment\na : true",
            "# comment\na empty : ", "# comment\na name true", "# comment\nA upper : true",
            "a group\n  b bad : true", "a group\n        b skipped : true",
            "a group\n\t    b mixed : true", "a action : true\n    b child : true"
        ] {
            XCTAssertThrowsError(try Configuration.parse(input)) { error in
                XCTAssertTrue(error.localizedDescription.contains("第 2 行"), error.localizedDescription)
            }
        }
        for invalid in [
            "a empty", "a group\n    x leaf : true\na different\n    y item : true",
            "a leaf : true\na group\n    b child : true", "a group\n    x leaf : true\n    x duplicate : true",
            "a group\n\tb child : true\nc other\n    x mixed : true",
            "@ a - group\nx - leaf : true", "a - legacy : true", "a group\n    b ok : true\n@ a"
        ] {
            XCTAssertThrowsError(try Configuration.parse(invalid), invalid)
        }
    }
    func testTabsAndPunctuationKeys() throws {
        let config = try Configuration.parse("a My-app\n\t: Colon\n\n# ignored\n\t\t- A - B : echo https://example.org")
        XCTAssertEqual(config.bindings.first?.sequence, ["a", ":", "-"])
        XCTAssertEqual(config.bindings.first?.label, "A - B")
        XCTAssertEqual(config.bindings.first?.action, "echo https://example.org")
    }
    func testBOMWindowsLineEndingsAndLeaderIsNotConfiguration() throws {
        let config = try Configuration.parse("\u{FEFF}# c\r\na test : true\r\n")
        XCTAssertEqual(config.bindings.map(\.sequence), [["a"]])
        XCTAssertThrowsError(try Configuration.parse("!leader option+space\na test : true"))
    }
    func testRapidNavigationInvalidKeyAndBack() throws {
        let c = try Configuration.parse(sample)
        var nav = Navigator()
        for _ in 0..<10000 {
            XCTAssertEqual(nav.press("a", config:c), .branch)
            XCTAssertEqual(nav.press("t", config:c), .branch)
            XCTAssertEqual(nav.press("n", config:c), .action(c.bindings[1]))
            nav.reset()
        }
        _ = nav.press("a",config:c)
        XCTAssertEqual(nav.press("x",config:c),.invalid)
        XCTAssertEqual(nav.path,["a"])
        nav.back(); nav.back(); XCTAssertTrue(nav.path.isEmpty)
    }
    func testStableDefaultColorsByPath() throws {
        // Pin values across test processes, including punctuation and nested Space.
        let config = try Configuration.parse("a Apps\n    <space> Space : true\ns System\n    c Capture : true\n@ Mail : true\nx Custom [#ABC] : true")
        XCTAssertEqual(config.nodesByPath[["a"]]?.iconTint.hex, "B692FF")
        XCTAssertEqual(config.nodesByPath[["a", " "]]?.iconTint.hex, "56DB90")
        XCTAssertEqual(config.nodesByPath[["s", "c"]]?.iconTint.hex, "51CCFF")
        XCTAssertEqual(config.nodesByPath[["@"]]?.iconTint.hex, "FFD351")
        XCTAssertEqual(config.nodesByPath[["x"]]?.iconTint.hex, "AABBCC")
    }

    func testBundledRCAndPathIndex() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let c = try Configuration.parse(String(contentsOf: root.appendingPathComponent("Sources/Prelude/Resources/preluderc"),encoding:.utf8))
        XCTAssertEqual(c.bindings.count,10)
        XCTAssertEqual(c.nodesByPath.count,14)
        XCTAssertEqual(c.bindings.first { $0.sequence == ["g","c"] }?.action,"open -t \"$HOME/.config/prelude/preluderc\"")
        XCTAssertTrue(c.bindings.allSatisfy { !$0.action.contains("...") })
    }
}
