// swift-tools-version: 5.9
import Foundation
import PackageDescription

let minimumMacOS = "14.0"
var appLinkerFlags = ["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]

// Swift Build can stamp the deployment target as the SDK version, which
// makes AppKit use legacy controls. Use the selected SDK for both builds.
if let root = ProcessInfo.processInfo.environment["SDKROOT"],
   let data = try? Data(contentsOf: URL(fileURLWithPath: root).appendingPathComponent("SDKSettings.json")),
   let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
   let version = settings["Version"] as? String {
    appLinkerFlags += ["-Xlinker", "-platform_version", "-Xlinker", "macos",
                       "-Xlinker", minimumMacOS, "-Xlinker", version]
}

let package = Package(
    name: "Prelude",
    platforms: [.macOS(minimumMacOS)],
    products: [.executable(name: "Prelude", targets: ["Prelude"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.0")
    ],
    targets: [
        .target(name: "PreludeCore", resources: [.copy("Resources/hugeicons.json")]),
        .executableTarget(name: "Prelude", dependencies: ["PreludeCore", .product(name: "Sparkle", package: "Sparkle")], resources: [
            .copy("Resources/Aurora.metal"),
            .copy("Resources/Leader.wav"),
            .copy("Resources/preluderc"),
            .copy("Resources/PreludeMenuTemplate.png")
        ], linkerSettings: [.unsafeFlags(appLinkerFlags)]),
        .testTarget(name: "PreludeCoreTests", dependencies: ["PreludeCore"]),
        .testTarget(name: "PreludeTests", dependencies: ["Prelude", "PreludeCore"])
    ]
)
