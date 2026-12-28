import Foundation

@MainActor
final class ActionRunner {
    var onError: ((String) -> Void)?
    private var processes: [ObjectIdentifier: Process] = [:]

    private static let environment: [String: String] = {
        var environment = ProcessInfo.processInfo.environment
        let inherited = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + inherited
        return environment
    }()

    func run(_ script: String, label: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-f", "-c", script]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.environment = Self.environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            Task { @MainActor in
                self?.processes.removeValue(forKey: ObjectIdentifier(finished))
                let status = finished.terminationStatus
                if status != 0 {
                    self?.onError?("“\(label)” 执行失败，退出码 \(status)。请在终端检查脚本或将输出重定向到日志。")
                }
            }
        }
        do {
            try process.run()
            processes[ObjectIdentifier(process)] = process
        } catch {
            onError?(error.localizedDescription)
        }
    }
}
