import XCTest
@testable import Prelude

final class ActionRunnerTests: XCTestCase {
    @MainActor
    func testShellEnvironmentAndFailureMessage() async {
        let runner = ActionRunner()
        let failed = expectation(description: "Report the script's exit status")
        runner.onError = { message in
            XCTAssertEqual(message, "“Sample” 执行失败，退出码 7。请在终端检查脚本或将输出重定向到日志。")
            failed.fulfill()
        }
        runner.run("""
            [[ -n $ZSH_VERSION && ! -o RCS && "$PWD" = "$HOME" ]] || exit 8
            [[ "$PATH" = /opt/homebrew/bin:/usr/local/bin:* ]] || exit 9
            exit 7
            """, label: "Sample")
        await fulfillment(of: [failed], timeout: 5)
    }
}
