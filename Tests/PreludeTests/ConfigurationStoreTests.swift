import XCTest
import PreludeCore
@testable import Prelude

final class ConfigurationStoreTests: XCTestCase {
    private let sample = "a Apps\n    x Test : echo hi\nb Other : true\n"

    @MainActor
    private func fixture(initial: String? = nil) throws -> ConfigurationStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("preluderc")
        try Data((initial ?? sample).utf8).write(to: url)
        let files = ConfigurationStore(url: url)
        files.start()
        return files
    }

    @MainActor
    private func waitFor(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), file: file, line: line)
    }

    @MainActor
    func testFirstLaunchInstallsDefaultOnceAndPreservesExistingBytes() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("nested/preluderc")
        let first = ConfigurationStore(url: url)
        first.start()
        XCTAssertNil(first.errorMessage)
        XCTAssertEqual(first.configuration?.bindings.count, 10)
        XCTAssertEqual(try Data(contentsOf: url), first.content)
        first.stop()

        let saved = Data("\u{feff}a Personal : echo 'ok'  \r\n".utf8)
        try saved.write(to: url, options: .atomic)
        let next = ConfigurationStore(url: url)
        next.start()
        defer { next.stop() }
        XCTAssertEqual(next.configuration?.bindings.first?.action, "echo 'ok'  ")
        XCTAssertEqual(try Data(contentsOf: url), saved)
    }

    @MainActor
    func testInvalidInitialFileBlocksNavigationUntilFirstGoodLoad() async throws {
        let files = try fixture(initial: "x Empty group")
        defer { files.stop() }
        XCTAssertNil(files.configuration)
        XCTAssertTrue(files.blockingError?.contains("第 1 行") == true)
        XCTAssertNil(files.reloadWarning)
        try Data(sample.utf8).write(to: files.url, options: .atomic)
        try await waitFor { files.configuration != nil }
        XCTAssertNil(files.blockingError)
        XCTAssertNil(files.reloadWarning)
        XCTAssertEqual(files.configuration?.bindings.count, 2)
    }

    @MainActor
    func testBadReloadKeepsValidTreeThenRecovers() async throws {
        let files = try fixture()
        defer { files.stop() }
        let bad = Data("# comment\na Unfinished".utf8)
        try bad.write(to: files.url)
        files.reload()
        try await waitFor { files.errorMessage != nil }
        XCTAssertTrue(files.reloadWarning?.contains("第 2 行") == true)
        XCTAssertNil(files.blockingError)
        XCTAssertEqual(files.configuration?.bindings.count, 2)
        XCTAssertEqual(files.content, bad)
        try Data([0xFF, 0xFE]).write(to: files.url)
        files.reload()
        try await waitFor { files.content == nil }
        XCTAssertEqual(files.errorMessage, "配置必须使用 UTF-8 编码。")
        XCTAssertEqual(files.configuration?.bindings.count, 2)
        try Data("c New : true".utf8).write(to: files.url)
        files.reload()
        try await waitFor { files.errorMessage == nil }
        XCTAssertEqual(files.configuration?.bindings.first?.sequence, ["c"])
        XCTAssertNil(files.reloadWarning)
        XCTAssertNil(files.blockingError)
    }

    @MainActor
    func testInFlightReadAndPausedEditsApplyLatestFileOnlyOnResume() async throws {
        let files = try fixture()
        defer { files.stop() }
        let first = "x First : true"
        try Data(first.utf8).write(to: files.url)
        files.reload()
        files.pause()
        let saved = try files.save(SequenceDocument("y Editor : true"), replacing: Data(first.utf8))
        XCTAssertEqual(files.content, saved)
        XCTAssertEqual(files.configuration?.tree.first?.key, "a")
        try Data("z External : true".utf8).write(to: files.url)
        files.reload()
        await Task.yield()
        XCTAssertEqual(files.configuration?.tree.first?.key, "a")
        files.resume()
        try await waitFor { files.configuration?.tree.first?.key == "z" }
    }

    @MainActor
    func testEditorSaveCancelsPendingReadWithoutDuplicateReload() async throws {
        let files = try fixture()
        defer { files.stop() }
        var loads = 0
        files.onLoad = { _ in loads += 1 }
        files.reload(force: true)
        var draft = try SequenceDocument(sample)
        draft.entries[0].name = "Edited"
        let saved = try files.save(draft, replacing: Data(sample.utf8))
        XCTAssertEqual(files.content, saved)
        XCTAssertEqual(files.configuration?.tree.first?.label, "Edited")
        files.reload()
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertEqual(files.configuration?.tree.first?.label, "Edited")
        XCTAssertEqual(loads, 1)
    }

    @MainActor
    func testChangedFileProtectsDirtyDraftUntilExplicitDiscard() async throws {
        let files = try fixture()
        defer { files.stop() }
        let editor = SequenceEditor()
        editor.sync(files)
        editor.enter(try XCTUnwrap(editor.items.first))
        let item = try XCTUnwrap(editor.items.first)
        editor.selection = item.id
        editor.binding(for: item).wrappedValue.name = "Draft"
        let other = "a Applications\n    x External : true\n"
        try Data(other.utf8).write(to: files.url)
        files.reload()
        try await waitFor { files.content == Data(other.utf8) }
        editor.sync(files)
        XCTAssertTrue(editor.dirty)
        XCTAssertTrue(editor.conflict)
        XCTAssertEqual(editor.selected?.name, "Draft")
        editor.save()
        XCTAssertEqual(try String(contentsOf: files.url, encoding: .utf8), other)
        editor.sync(files, discard: true)
        XCTAssertFalse(editor.dirty)
        XCTAssertFalse(editor.conflict)
        XCTAssertEqual(editor.ancestors.map(\.name), ["Applications"])
        XCTAssertEqual(editor.selected?.name, "External")
    }

    @MainActor
    func testImmediateSaveAndDiscardSeeExternalChangesBeforeWatcherFires() throws {
        let files = try fixture()
        defer { files.stop() }
        let editor = SequenceEditor()
        editor.sync(files)
        let original = try XCTUnwrap(editor.items.last)
        editor.selection = original.id
        editor.binding(for: original).wrappedValue.name = "Draft"
        // No suspension between these operations. The watcher hasn't fired yet.
        let external = Data("b External : true\n".utf8)
        try external.write(to: files.url, options: .atomic)
        editor.save()
        XCTAssertTrue(editor.dirty)
        XCTAssertTrue(editor.conflict)
        XCTAssertEqual(editor.selected?.name, "Draft")
        XCTAssertEqual(try Data(contentsOf: files.url), external)
        let latest = Data("b Latest : true\n".utf8)
        try latest.write(to: files.url, options: .atomic)
        editor.sync(files, discard: true)
        XCTAssertFalse(editor.dirty)
        XCTAssertFalse(editor.conflict)
        XCTAssertEqual(editor.selected?.name, "Latest")
        XCTAssertEqual(files.content, latest)
        XCTAssertEqual(files.configuration?.bindings.first?.label, "Latest")
    }

    @MainActor
    func testDraftCanResumeWhenFileReturnsToItsOriginalContent() throws {
        let files = try fixture()
        defer { files.stop() }
        let editor = SequenceEditor()
        editor.sync(files)
        let item = try XCTUnwrap(editor.items.last)
        editor.binding(for: item).wrappedValue.name = "Local"
        try Data("b External : true".utf8).write(to: files.url)
        editor.save()
        XCTAssertTrue(editor.conflict)
        try Data(sample.utf8).write(to: files.url)
        files.refreshFromDisk()
        editor.sync(files)
        XCTAssertFalse(editor.conflict)
        XCTAssertFalse(editor.dirty)
        XCTAssertNil(editor.problem)
        XCTAssertEqual(files.configuration?.tree.last?.label, "Local")
        XCTAssertEqual(try String(contentsOf: files.url, encoding: .utf8),
                       sample.replacingOccurrences(of: "Other", with: "Local"))
    }

    @MainActor
    func testEditingAncestorAndReorderingKeepsScriptsAndSelection() throws {
        let files = try fixture()
        defer { files.stop() }
        let editor = SequenceEditor()
        editor.sync(files)
        let group = try XCTUnwrap(editor.items.first)
        editor.enter(group)
        XCTAssertEqual(editor.otherOwner(of: "b", for: group), "Other")
        editor.binding(for: group).wrappedValue.key = "g"
        var command = SequenceEntry()
        command.key = "y"
        command.name = "Second"
        command.script = "echo '# note'"
        editor.add(command)
        let second = editor.binding(for: command, indexHint: 1)
        editor.move(IndexSet(integer: 1), to: 0)
        XCTAssertEqual(editor.selected?.id, command.id)
        second.wrappedValue.name = "Moved"
        XCTAssertEqual(editor.items.map(\.name), ["Moved", "Test"])
        editor.save()
        XCTAssertNil(editor.problem)
        XCTAssertEqual(files.configuration?.bindings.map(\.sequence), [["g", "y"], ["g", "x"], ["b"]])
        XCTAssertEqual(files.configuration?.bindings.first?.action, command.script)
        editor.delete(command)
        XCTAssertEqual(editor.selected?.key, "x")
        editor.delete(try XCTUnwrap(editor.ancestors.last))
        XCTAssertTrue(editor.path.isEmpty)
        XCTAssertEqual(editor.items.map(\.key), ["b"])
        editor.save()
        XCTAssertEqual(files.configuration?.tree.map(\.key), ["b"])
    }
}
