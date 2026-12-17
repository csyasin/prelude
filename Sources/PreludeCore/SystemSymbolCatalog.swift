import Foundation

/// Read names only. Image creation stays lazy in the symbol grid.
public enum SystemSymbolCatalog {
    private struct Availability: Decodable {
        let symbols: [String: String]
    }

    public static let names: [String] = {
        // These system resources can differ between OS releases. Keep both
        // sources independent and allow exact-name lookup even without a catalog.
        let bundle = Bundle(path: "/System/Library/CoreServices/CoreGlyphs.bundle")
        func read<T: Decodable>(_ name: String, as type: T.Type) -> T? {
            guard let url = bundle?.url(forResource: name, withExtension: "plist"),
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? PropertyListDecoder().decode(type, from: data)
        }
        let ordered = read("symbol_order", as: [String].self) ?? []
        let available = read("name_availability", as: Availability.self)?.symbols.keys.sorted() ?? []
        var seen = Set<String>()
        return (ordered + available).filter { seen.insert($0).inserted }
    }()
}
