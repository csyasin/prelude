import XCTest
import PreludeCore

final class SystemSymbolCatalogTests: XCTestCase {
    func testCatalogIncludesSystemOrderAndAdditionalAvailableNames() throws {
        let catalog = SystemSymbolCatalog.names
        let names = Set(catalog)
        XCTAssertEqual(catalog.count, names.count)
        XCTAssertTrue(names.contains("tortoise.circle.fill"))
        let root = URL(fileURLWithPath: "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources")
        let order = try PropertyListDecoder().decode([String].self,
            from: Data(contentsOf: root.appendingPathComponent("symbol_order.plist")))
        XCTAssertTrue(names.isSuperset(of: order))
        let availability = root.appendingPathComponent("name_availability.plist")
        if FileManager.default.fileExists(atPath: availability.path) {
            let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: availability), format: nil)
            let symbols = try XCTUnwrap((plist as? [String: Any])?["symbols"] as? [String: Any])
            XCTAssertTrue(names.isSuperset(of: symbols.keys))
        }
        print("System symbol names: \(catalog.count)")
    }
}
