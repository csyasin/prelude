import AppKit
import XCTest
@testable import PreludeCore

final class HugeIconsTests: XCTestCase {
    func testOfflineCatalog() throws {
        XCTAssertEqual(HugeIcons.names.count, 6114)
        XCTAssertNil(HugeIcons.svg("not-an-icon"))
        for name in HugeIcons.names {
            try autoreleasepool {
                let image = try XCTUnwrap(NSImage(data: XCTUnwrap(HugeIcons.svg(name))), name)
                XCTAssertEqual(image.size, NSSize(width: 24, height: 24), name)
            }
        }
    }

    func testSearchRanking() {
        let index = IconSearchIndex(names: ["a-b-c", "alfa-beta-car", "abcd", "axx.xxb.xxcxx", "bca", "xabc"])
        XCTAssertEqual(index.search("ABC"), ["a-b-c", "abcd", "xabc", "alfa-beta-car", "axx.xxb.xxcxx"])
        XCTAssertEqual(index.search("a.a_b"), ["alfa-beta-car"])
        XCTAssertTrue(index.search("bbb").isEmpty)
        XCTAssertEqual(index.search("abc").last, "axx.xxb.xxcxx")
        XCTAssertTrue(index.search("图标").isEmpty)
    }

    func testSearchBoundaries() {
        let long = String(repeating: "a", count: 64)
        let index = IconSearchIndex(names: [long])
        XCTAssertEqual(index.search(long), [long])
        XCTAssertTrue(index.search(long + "a").isEmpty)
        XCTAssertEqual(HugeIcons.search("  "), HugeIcons.names)
        XCTAssertEqual(HugeIcons.search("Volume HIGH").first, "volume-high")
        XCTAssertEqual(HugeIcons.search("Arrow-Up-01").first, "arrow-up-01")
        XCTAssertEqual(HugeIcons.search("arrow-up01").first, "arrow-up01")
        XCTAssertTrue(HugeIcons.search("vlmh").contains("volume-high"))
    }

    func testIndexedMatchesAgreeWithSubsequenceScan() {
        for query in ["a", "abc", "vv", "01", "mr", "vlmh", "zz", "arrowup", "comd", "grid"] {
            let expected = HugeIcons.names.filter { name in
                var letters = name.makeIterator()
                return query.allSatisfy { letter in
                    while let next = letters.next() {
                        if next == letter { return true }
                    }
                    return false
                }
            }
            XCTAssertEqual(HugeIcons.search(query).sorted(), expected, query)
        }
    }
}
