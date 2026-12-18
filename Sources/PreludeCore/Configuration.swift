import Foundation

public struct ConfigError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

/// Navigation uses the actual character. File tokens and keycap symbols are independent.
public enum SequenceKey {
    public static let spaceSymbol = "␣"
    private static let spaceToken = "<space>"

    public static func isValid(_ key: String) -> Bool {
        guard key.utf8.count == 1, let byte = key.utf8.first else { return false }
        return (32...126).contains(byte) && key == key.lowercased() && key != "#"
    }

    static func parse(_ text: String) -> String? {
        if text == spaceToken { return " " }
        return isValid(text) ? text : nil
    }

    static func token(_ key: String) -> String { key == " " ? spaceToken : key }
    static func display(_ key: String) -> String { key == " " ? spaceSymbol : key.uppercased() }
    static func accessibilityLabel(_ key: String) -> String { key == " " ? "空格键" : key }
}

public struct Binding: Equatable, Sendable {
    public let sequence: [String]
    public let label: String
    public let action: String
}
public struct Configuration {
    public let tree: [KeyNode]
    public let bindings: [Binding]
    public let nodesByPath: [[String]: KeyNode]
    public static func parse(_ text: String) throws -> Configuration {
        let tree = try PreludeRC.parse(text)
        let flat = tree.flatMap(\.flattened)
        return Configuration(tree: tree, bindings: flat.compactMap(\.binding),
                             nodesByPath: Dictionary(uniqueKeysWithValues: flat.map { ($0.path, $0) }))
    }
}
public struct KeyNode: Identifiable {
    public let path: [String]
    public let label: String
    public let binding: Binding?
    public let children: [KeyNode]
    public internal(set) var iconName: String?
    /// Normalized sRGB digits without the configuration's leading #.
    public internal(set) var colorHex: String?
    static func identifier(for path: [String]) -> String { path.joined(separator: "\u{1F}") }
    public var id: String { Self.identifier(for: path) }
    public var iconTint: IconTint { IconTint(path: path, colorHex: colorHex) }
    public var key: String { path.last! }
    public var keyDisplay: String { SequenceKey.display(key) }
    public var keyAccessibilityLabel: String { SequenceKey.accessibilityLabel(key) }
    public var flattened: [KeyNode] { [self] + children.flatMap(\.flattened) }
}

/// Default colors are stable for the same key sequence across app launches.
/// They are display values and must never be written back as explicit colors.
public struct IconTint: Equatable {
    private static let palette = ["FF5775", "FF9D42", "FFD351", "56DB90", "33D9C2",
                                  "51CCFF", "619AFF", "B692FF", "F48BE7"]
    public let hex: String
    public let isCustom: Bool

    init(path: [String], colorHex: String?) {
        isCustom = colorHex != nil
        if let colorHex {
            hex = colorHex
            return
        }
        // FNV-1a uses a fixed seed, unlike Swift's per-process hashValue.
        let hash = KeyNode.identifier(for: path).utf8.reduce(UInt64(0xcbf29ce484222325)) {
            ($0 ^ UInt64($1)) &* 0x100000001b3
        }
        // Mix in higher bits before reducing short, similar paths to nine colors.
        let mixed = hash ^ (hash >> 16)
        hex = Self.palette[Int(mixed % UInt64(Self.palette.count))]
    }
}

public struct Navigator {
    public private(set) var path: [String] = []
    public init() {}
    public mutating func reset() { path = [] }
    public mutating func back() { if !path.isEmpty { path.removeLast() } }
    public enum Result: Equatable { case branch, action(Binding), invalid }
    public mutating func press(_ key: String, config: Configuration) -> Result {
        let next = path + [key]
        guard let node = config.nodesByPath[next] else { return .invalid }
        path = next
        if let binding = node.binding { return .action(binding) }
        return .branch
    }
}
