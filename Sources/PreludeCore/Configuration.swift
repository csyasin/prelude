import Foundation

public struct ConfigError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

public struct Binding: Equatable, Sendable {
    public let sequence: [String]
    public let label: String
    public let action: String
}

public struct Configuration: Sendable {
    public let tree: [KeyNode]
    public let bindings: [Binding]
    public let nodesByPath: [[String]: KeyNode]
    public let largestGroupSize: Int

    public static func parse(_ text: String) throws -> Configuration {
        try Configuration(tree: PreludeRC(text).parse())
    }

    init(tree: [KeyNode]) {
        var largestGroupSize = tree.count
        var bindings: [Binding] = []
        var nodes: [[String]: KeyNode] = [:]
        for root in tree {
            root.visit { node in
                largestGroupSize = max(largestGroupSize, node.children.count)
                nodes[node.path] = node
                if let binding = node.binding { bindings.append(binding) }
            }
        }
        self.tree = tree
        self.bindings = bindings
        self.nodesByPath = nodes
        self.largestGroupSize = largestGroupSize
    }
}

public struct KeyNode: Identifiable, Sendable {
    let sourceIndex: Int
    public let path: [String]
    public let label: String
    public let binding: Binding?
    public let children: [KeyNode]
    public let iconName: String?
    /// Normalized sRGB digits without the configuration's leading #.
    public let colorHex: String?
    static func identifier(for path: [String]) -> String { path.joined(separator: "\u{1F}") }
    public var id: String { Self.identifier(for: path) }
    public var iconTint: IconTint { IconTint(path: path, colorHex: colorHex) }
    public var key: String { path.last! }
    public var keyDisplay: String { SequenceKey.display(key) }
    public var keyAccessibilityLabel: String { SequenceKey.accessibilityLabel(key) }

    fileprivate func visit(_ body: (KeyNode) -> Void) {
        body(self)
        for child in children { child.visit(body) }
    }

    public var flattened: [KeyNode] {
        var result: [KeyNode] = []
        visit { result.append($0) }
        return result
    }
}

public struct Navigator {
    public enum Result: Equatable { case branch, action(Binding), invalid }
    public private(set) var path: [String] = []

    public init() {}

    public mutating func reset() { path.removeAll(keepingCapacity: true) }
    public mutating func back() { _ = path.popLast() }

    public mutating func press(_ key: String, config: Configuration, keepLevelOnAction: Bool = false) -> Result {
        path.append(key)
        guard let node = config.nodesByPath[path] else {
            path.removeLast()
            return .invalid
        }
        guard let binding = node.binding else { return .branch }
        if keepLevelOnAction { path.removeLast() }
        return .action(binding)
    }
}
