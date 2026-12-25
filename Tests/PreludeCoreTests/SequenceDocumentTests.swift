import XCTest
@testable import PreludeCore

final class SequenceDocumentTests: XCTestCase {
    private let sample = """
    # header
    x 根指令 : printf "a: #b"
    a 应用 [folder-01 #FA0]
        s Safari : open https://example.org/a#section
        # group
        b 工具
            c 子项
                <space> 空格 : echo "$HOME"
            p 另一条 : true
        t 终端 : open -a Terminal
        z 最后 : echo 'x'
    g 前往
        f Finder : open -b com.apple.finder
    y 根 : true
    # end

    """

    func testEditorTintMatchesRuntimeThroughEditsAndReloads() throws {
        var document = try SequenceDocument(sample)
        func check(_ draft: SequenceDocument) throws {
            let runtime = try Configuration.parse(draft.serialized())
            func compare(_ entries: [SequenceEntry], parent: [String]) throws {
                for entry in entries {
                    let path = parent + [entry.key]
                    let node = try XCTUnwrap(runtime.nodesByPath[path])
                    let tint = entry.iconTint(parentPath: parent)
                    XCTAssertEqual(tint, node.iconTint)
                    XCTAssertEqual(tint.isCustom, node.colorHex != nil)
                    if let custom = node.colorHex { XCTAssertEqual(tint.hex, custom) }
                    try compare(entry.children, parent: path)
                }
            }
            try compare(draft.entries, parent: [])
        }

        try check(document)
        let initial = document.entries[0].iconTint(parentPath: [])
        document.entries[0].color = "010203"
        try check(document)
        document.entries[0].color = ""
        document.entries[0].name = "改名"
        document.entries.swapAt(0, 1)
        document.entries[0].key = " "
        try check(document)
        let reloaded = try SequenceDocument(document.serialized())
        XCTAssertEqual(reloaded.entries[1].iconTint(parentPath: []), initial)
        XCTAssertEqual(reloaded.entries[1].color, "")
    }

    func testUnchangedAndSingleEditPreserveFormatting() throws {
        let original = "\u{FEFF}" + sample.replacingOccurrences(of: "\n", with: "\r\n")
            .replacingOccurrences(of: "s Safari", with: "s   Safari")
        var document = try SequenceDocument(original)
        XCTAssertEqual(try document.serialized(), original)
        document.entries[1].children[2].name = "Terminal"
        XCTAssertEqual(try document.serialized(), original.replacingOccurrences(of: "终端", with: "Terminal"))
    }

    func testGroupRenameKeepsChildren() throws {
        var document = try SequenceDocument(sample)
        document.entries[1].key = " "
        document.entries[1].name = "常用"
        let text = try document.serialized()
        XCTAssertEqual(text.components(separatedBy: "<space> 常用 [folder-01 #FFAA00]").count, 2)
        let config = try Configuration.parse(text)
        XCTAssertEqual(config.nodesByPath[[" ", "b", "c", " "]]?.binding?.action, "echo \"$HOME\"")
        XCTAssertEqual(config.nodesByPath[[" ", "z"]]?.label, "最后")
    }

    func testMoveMixedSiblingsRebuildsParentAndRootContext() throws {
        var document = try SequenceDocument(sample)
        document.entries.swapAt(0, 1)
        document.entries[0].children.swapAt(0, 1)
        let text = try document.serialized()
        XCTAssertTrue(text.contains("# group\n    b"))
        XCTAssertTrue(text.contains("a 应用 [folder-01 #FA0]"))
        XCTAssertTrue(text.hasSuffix("# end\n"))
        let config = try Configuration.parse(text)
        XCTAssertEqual(config.tree.map(\.key), ["a", "x", "g", "y"])
        XCTAssertEqual(config.tree[0].children.map(\.key), ["b", "s", "t", "z"])
        XCTAssertEqual(config.bindings.map(\.sequence),
                       [["a","b","c"," "], ["a","b","p"], ["a","s"], ["a","t"], ["a","z"], ["x"], ["g","f"], ["y"]])
        XCTAssertEqual(config.nodesByPath[["a","s"]]?.binding?.action, "open https://example.org/a#section")
    }

    func testDeletingNestedGroupRemovesOnlyItsSubtree() throws {
        var draft = try SequenceDocument("a 应用\n    b 工具\n        c 子项 : echo child\n    d 同级 : echo sibling\nb 根 : true")
        draft.entries[0].children.remove(at: 0)
        let parsed = try Configuration.parse(draft.serialized())
        XCTAssertNil(parsed.nodesByPath[["a", "b"]])
        XCTAssertEqual(parsed.bindings.map(\.sequence), [["a", "d"], ["b"]])
        XCTAssertEqual(parsed.bindings.map(\.action), ["echo sibling", "true"])
    }

    func testTabIndentSurvivesReorderingAndNewLevels() throws {
        var document = try SequenceDocument("a Apps\n\tc Chrome : open -a Chrome\n\tf Finder : open -a Finder\n")
        document.entries[0].children.swapAt(0, 1)
        var group = SequenceEntry(isGroup: true)
        group.key = "c"
        group.name = "Chrome"
        group.children = [document.entries[0].children.remove(at: 1)]
        document.entries[0].children.append(group)
        XCTAssertEqual(try document.serialized(),
                       "a Apps\n\tf Finder : open -a Finder\n\tc Chrome\n\t\tc Chrome : open -a Chrome\n")
        document.entries[0].name = "A: B"
        XCTAssertThrowsError(try document.serialized())
    }

    func testCreateStyleAndDelete() throws {
        var document = try SequenceDocument("# header")
        var group = SequenceEntry(isGroup: true)
        group.key = "."
        group.name = "工具"
        var command = SequenceEntry()
        command.key = " "
        command.name = "打印"
        command.iconName = "computer-terminal-01"
        command.color = "0099FF"
        command.script = "  printf 'x: # @ [red]' | cat  "
        group.children = [command]
        document.entries = [group]
        let serialized = try document.serialized()
        XCTAssertEqual(command.keyLabel, "␣")
        XCTAssertEqual(command.keyAccessibilityLabel, "空格键")
        XCTAssertTrue(serialized.hasPrefix("# header\n. 工具\n    <space> 打印 [computer-terminal-01 #0099FF]"))
        XCTAssertEqual(try Configuration.parse(serialized).bindings.first?.action, command.script)
        document = try SequenceDocument(serialized)
        document.entries.removeAll()
        XCTAssertThrowsError(try document.serialized())
    }

    func testRejectsTabBindingButPreservesTabIndentAndScript() throws {
        var document = try SequenceDocument("a Apps\n\tc Chrome : echo 'a@b\t<tab>'\n")
        document.entries[0].key = "\t"
        XCTAssertThrowsError(try document.serialized())
        document.entries[0].key = "a"
        document.entries[0].children[0].key = "\t"
        XCTAssertThrowsError(try document.serialized())
        document.entries[0].children[0].key = "@"
        XCTAssertEqual(try document.serialized(), "a Apps\n\t@ Chrome : echo 'a@b\t<tab>'\n")
    }

    func testRejectsIncompleteAmbiguousAndDuplicateDrafts() throws {
        let document = try SequenceDocument(sample)
        let edits: [(inout SequenceEntry) -> Void] = [
            { $0.key = "a" }, { $0.key = "\n" }, { $0.key = "#" }, { $0.key = "ab" },
            { $0.name = "  " }, { $0.name = "a:b" }, { $0.name = "name [tag]" },
            { $0.script = " " }, { $0.script = "first\nx second : true" },
            { $0.isGroup = true }, { $0.color = "ZZZZZZ" }
        ]
        for edit in edits {
            var draft = document
            edit(&draft.entries[0])
            XCTAssertThrowsError(try draft.serialized())
        }
    }

    func testSaveKeepsSymlinkAndRefusesStaleOrInvalidWrite() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let target = folder.appendingPathComponent("source")
        let link = folder.appendingPathComponent("preluderc")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let original = Data(sample.utf8)
        try original.write(to: target)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        var document = try SequenceDocument(sample)
        document.entries[0].key = ""
        XCTAssertThrowsError(try document.save(to: link, replacing: original))
        XCTAssertEqual(try Data(contentsOf: target), original)
        document.entries[0].key = "v"
        let saved = try document.save(to: link, replacing: original)
        XCTAssertEqual(try Data(contentsOf: target), saved)
        XCTAssertTrue(try link.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true)
        try original.write(to: target)
        XCTAssertThrowsError(try document.save(to: link, replacing: saved))
        XCTAssertEqual(try Data(contentsOf: target), original)
    }
}
