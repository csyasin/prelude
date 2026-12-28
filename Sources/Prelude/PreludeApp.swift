import AppKit
import PreludeCore

struct LaunchOptions {
    let preview: Bool
    let configURL: URL
    let checkURL: URL?

    init(arguments: [String] = CommandLine.arguments) throws {
        func file(after flag: String) throws -> URL? {
            guard let index = arguments.firstIndex(of: flag) else { return nil }
            guard arguments.indices.contains(index + 1), !arguments[index + 1].isEmpty,
                  !arguments[index + 1].hasPrefix("--") else {
                throw ConfigError("\(flag) 需要指定配置文件路径。")
            }
            return URL(fileURLWithPath: arguments[index + 1])
        }
        preview = arguments.contains("--preview")
        checkURL = try file(after: "--check-config")
        configURL = try file(after: "--config") ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/prelude/preluderc")
    }
}

@main
enum PreludeApp {
    @MainActor
    static func main() {
        let options: LaunchOptions
        do {
            options = try LaunchOptions()
            if let url = options.checkURL {
                let config = try Configuration.parse(String(contentsOf: url, encoding: .utf8))
                print("Valid: \(config.bindings.count) shell actions, \(config.nodesByPath.count) nodes")
                return
            }
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }

        let application = NSApplication.shared
        let delegate = AppDelegate(options: options)
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
