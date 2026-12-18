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
    public let map: MindMap
    public let nodesByPath: [[String]: KeyNode]
    public static func parse(_ text: String) throws -> Configuration {
        let tree = try PreludeRC.parse(text)
        let flat = tree.flatMap(\.flattened)
        return Configuration(tree: tree, bindings: flat.compactMap(\.binding), map: MindMap(tree: tree), nodesByPath: Dictionary(uniqueKeysWithValues: flat.map { ($0.path, $0) }))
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

/// Default colors are stable for a full key sequence during this process only.
/// They are display values and must never be written back as explicit colors.
public struct IconTint: Equatable {
    private static let palette = ["FF5775", "FF9D42", "FFD351", "56DB90", "33D9C2",
                                  "51CCFF", "619AFF", "B692FF", "F48BE7"]
    public let hex: String
    public let isCustom: Bool

    init(path: [String], colorHex: String?) {
        isCustom = colorHex != nil
        let hash = UInt(bitPattern: KeyNode.identifier(for: path).hashValue)
        hex = colorHex ?? Self.palette[Int(hash % UInt(Self.palette.count))]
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

/// Stable geometry is computed on configuration load, never per keystroke.
public struct MindMap {
    public struct Item: Identifiable {
        public let node: KeyNode
        public let x: Double
        public let y: Double
        public var id: String { node.id }
    }
    public struct Edge: Identifiable, Sendable {
        public let parent: String?
        public let child: String
        public let path: [String]
        public let x1: Double
        public let y1: Double
        public let x2: Double
        public let y2: Double
        public var id: String { child }
    }
    public let items: [Item]
    public let edges: [Edge]
    public let branches: [BranchRouting]
    public let width: Double
    public let height: Double
    public let rootY: Double
    public static let nodeWidth: Double = 174
    public static let column: Double = 264
    public init(tree: [KeyNode]) {
        var items: [Item] = []
        var edges: [Edge] = []
        var cursor: Double = 32
        func center(_ children: [Item]) -> Double {
            guard !children.isEmpty else { return 32 }
            let mid = children.count / 2
            return children.count.isMultiple(of: 2) ? (children[mid - 1].y + children[mid].y) / 2 : children[mid].y
        }
        func visit(_ node: KeyNode) -> Item {
            let children = node.children.map(visit)
            let y: Double
            if !children.isEmpty { y = center(children) }
            else { y = cursor; cursor += 54 }
            let item = Item(node: node, x: Double(node.path.count) * Self.column, y: y)
            items.append(item)
            for child in children {
                edges.append(Edge(parent: node.id, child: child.id, path: child.node.path, x1: item.x + Self.nodeWidth, y1: y, x2: child.x, y2: child.y))
            }
            return item
        }
        var roots: [Item] = []
        for node in tree { roots.append(visit(node)); cursor += 22 }
        let rootY = center(roots)
        for root in roots {
            edges.append(Edge(parent: nil, child: root.id, path: root.node.path, x1: Self.nodeWidth, y1: rootY, x2: root.x, y2: root.y))
        }
        self.items = items; self.edges = edges; self.rootY = rootY
        // Keep branch order deterministic, independent of Dictionary iteration order.
        let groups = Dictionary(grouping: edges, by: { $0.parent ?? "" })
        self.branches = groups.keys.sorted().map { BranchRouting(edges: groups[$0]!) }
        self.width = (items.map(\.x).max() ?? 0) + Self.nodeWidth + 24
        self.height = max(180, cursor + 6)
    }
}
