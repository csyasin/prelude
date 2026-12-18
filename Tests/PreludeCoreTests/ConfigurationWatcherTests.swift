import XCTest
@testable import PreludeCore

final class ConfigurationWatcherTests: XCTestCase {
    private let files = FileManager.default
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func setUpWithError() throws {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try files.removeItem(at: folder)
    }

    @MainActor
    func testWritesReplacementAndRecreationThroughLinkedDirectory() async throws {
        let target = folder.appendingPathComponent("dotfiles")
        let link = folder.appendingPathComponent("prelude")
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        try files.createSymbolicLink(at: link, withDestinationURL: target)
        let file = target.appendingPathComponent("preluderc")
        try Data("original".utf8).write(to: file)

        var next = expectation(description: "write")
        let watcher = ConfigurationWatcher(url: link.appendingPathComponent("preluderc")) {
            next.fulfill()
        }
        defer { withExtendedLifetime(watcher) {} }
        try Data("edited".utf8).write(to: file)
        await fulfillment(of: [next], timeout: 2)
        next = expectation(description: "atomic save")
        try Data("replaced".utf8).write(to: file, options: .atomic)
        await fulfillment(of: [next], timeout: 2)
        next = expectation(description: "delete")
        try files.removeItem(at: file)
        await fulfillment(of: [next], timeout: 2)
        next = expectation(description: "recreate")
        try Data("restored".utf8).write(to: file)
        await fulfillment(of: [next], timeout: 2)
        next = expectation(description: "write on new inode")
        try Data("latest".utf8).write(to: file)
        await fulfillment(of: [next], timeout: 2)
    }

    @MainActor
    func testLinkedFileSurvivesTargetReplacement() async throws {
        let target = folder.appendingPathComponent("target")
        let link = folder.appendingPathComponent("preluderc")
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        let file = target.appendingPathComponent("rc")
        try Data().write(to: file)
        try files.createSymbolicLink(at: link, withDestinationURL: file)
        var next = expectation(description: "atomic replacement")
        let watcher = ConfigurationWatcher(url: link) { next.fulfill() }
        defer { withExtendedLifetime(watcher) {} }
        try Data("replacement".utf8).write(to: file, options: .atomic)
        await fulfillment(of: [next], timeout: 2)
        next = expectation(description: "target edited in place")
        try Data("updated".utf8).write(to: file)
        await fulfillment(of: [next], timeout: 2)
    }

    @MainActor
    func testUnrelatedFileAndStoppedWatcherDoNotNotify() async throws {
        let file = folder.appendingPathComponent("preluderc")
        try Data().write(to: file)
        var notifications = 0
        var watcher: ConfigurationWatcher? = ConfigurationWatcher(url: file) { notifications += 1 }
        try Data().write(to: folder.appendingPathComponent("other"))
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(notifications, 0)
        XCTAssertNotNil(watcher)
        watcher = nil
        try Data("ignored".utf8).write(to: file)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(notifications, 0)
    }
}
