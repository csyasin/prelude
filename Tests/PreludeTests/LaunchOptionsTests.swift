import XCTest
@testable import Prelude

final class LaunchOptionsTests: XCTestCase {
    func testMissingPathDoesNotStartTheLauncherOrConsumeAnotherFlag() {
        for flag in ["--config", "--check-config"] {
            for suffix in [[], [""], ["--preview"], ["--config", "/tmp/other"]] {
                XCTAssertThrowsError(try LaunchOptions(arguments: ["Prelude", flag] + suffix)) { error in
                    XCTAssertTrue(error.localizedDescription.contains(flag))
                }
            }
        }
    }

    func testCommandLineModesRemainIndependent() throws {
        let options = try LaunchOptions(arguments: ["Prelude", "--config", "/tmp/custom", "--preview",
                                                   "--check-config", "/tmp/check"])
        XCTAssertTrue(options.preview)
        XCTAssertEqual(options.configURL.path, "/tmp/custom")
        XCTAssertEqual(options.checkURL?.path, "/tmp/check")
        let defaults = try LaunchOptions(arguments: ["Prelude"])
        XCTAssertFalse(defaults.preview)
        XCTAssertNil(defaults.checkURL)
        XCTAssertTrue(defaults.configURL.path.hasSuffix("/.config/prelude/preluderc"))
    }
}
