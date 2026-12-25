import Foundation

/// The packaged app carries the same offline catalog as SwiftPM builds and tests.
public enum HugeIcons {
    private static let paths: [String: String] = {
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        guard let url = bundle.url(forResource: "hugeicons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let paths = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return paths
    }()

    public static let names = paths.keys.sorted()
    private static let index = IconSearchIndex(names: names)

    public static func contains(_ name: String) -> Bool { paths[name] != nil }

    public static func search(_ query: String) -> [String] {
        index.search(query)
    }

    public static func svg(_ name: String) -> Data? {
        guard let body = paths[name] else { return nil }
        return Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">\#(body)</svg>"#.utf8)
    }
}

/// Each character indexes a bitset of names and, within each name, a bitset of
/// positions. The importer bounds normalized IDs to 64 ASCII letters/digits.
struct IconSearchIndex {
    private static let alphabetSize = 36
    private let names: [String]
    private let postings: [[UInt64]]
    private let positions: [UInt64]
    private let lengths: [Int]
    private let initials: [UInt64]

    private static func code(_ byte: UInt8) -> Int? {
        switch byte {
        case 97...122: return Int(byte - 97)
        case 65...90: return Int(byte - 65)
        case 48...57: return Int(byte - 48) + 26
        default: return nil
        }
    }

    init(names: [String]) {
        self.names = names
        var postings = Array(repeating: [UInt64](repeating: 0, count: (names.count + 63) / 64),
                             count: Self.alphabetSize)
        var positions = [UInt64](repeating: 0, count: names.count * Self.alphabetSize)
        var lengths = [Int](repeating: 0, count: names.count)
        var initials = [UInt64](repeating: 0, count: names.count)
        for (id, name) in names.enumerated() {
            var start = true
            for byte in name.utf8 {
                guard let c = Self.code(byte) else { start = true; continue }
                let bit = UInt64(1) << lengths[id]
                if start { initials[id] |= bit }
                start = false
                postings[c][id / 64] |= UInt64(1) << (id % 64)
                positions[id * Self.alphabetSize + c] |= bit
                lengths[id] += 1
            }
        }
        self.postings = postings
        self.positions = positions
        self.lengths = lengths
        self.initials = initials
    }

    func search(_ query: String) -> [String] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return names }
        var codes: [Int] = []
        for byte in text.utf8 {
            if byte == 45 || byte == 46 || byte == 95 || byte == 32 { continue }
            guard let c = Self.code(byte), codes.count < 64 else { return [] }
            codes.append(c)
        }
        guard let first = codes.first else { return [] }

        // Intersect 64 candidates at a time, then visit only set bits. Stable
        // buckets keep ties alphabetical without sorting a new array per key.
        let literal = text.lowercased()
        var buckets = [[String]](repeating: [], count: 7)
        for word in postings[first].indices {
            var candidates = postings[first][word]
            for c in codes.dropFirst() {
                candidates &= postings[c][word]
                if candidates == 0 { break }
            }
            while candidates != 0 {
                let id = word * 64 + candidates.trailingZeroBitCount
                candidates &= candidates - 1
                if let rank = rank(id, codes: codes) {
                    // Some different IDs normalize to exactly the same letters.
                    let bucket = rank == 0 && names[id] == literal ? 0 : rank + 1
                    buckets[bucket].append(names[id])
                }
            }
        }
        return buckets.flatMap { $0 }
    }

    private func rank(_ id: Int, codes: [Int]) -> Int? {
        guard lengths[id] >= codes.count else { return nil }
        let base = id * Self.alphabetSize
        var remaining = UInt64.max
        var contiguous = positions[base + codes[0]]
        var wordStarts = contiguous & initials[id]
        for c in codes {
            let matches = positions[base + c] & remaining
            guard matches != 0 else { return nil }
            // Advancing past the earliest match leaves the longest possible suffix.
            remaining = UInt64.max << (matches.trailingZeroBitCount + 1)
        }
        if lengths[id] == codes.count { return 0 }
        for c in codes.dropFirst() {
            let mask = positions[base + c]
            contiguous = (contiguous << 1) & mask
            wordStarts = (UInt64.max << (wordStarts.trailingZeroBitCount + 1)) & mask & initials[id]
        }
        if contiguous & (UInt64(1) << (codes.count - 1)) != 0 { return 1 }
        if contiguous != 0 { return 2 }
        if wordStarts != 0 { return 3 }
        return positions[base + codes[0]] & 1 != 0 ? 4 : 5
    }
}
