/// Default colors are stable for the same key sequence across app launches.
/// They are display values and must never be written back as explicit colors.
public struct IconTint: Equatable, Sendable {
    private static let palette = ["FF5775", "FF9D42", "FFD351", "56DB90", "33D9C2",
                                  "51CCFF", "619AFF", "B692FF", "F48BE7"]
    public let hex: String
    public let isCustom: Bool

    /// Both the file parser and the editor store six uppercase sRGB digits.
    public static func normalizedHex(_ digits: some StringProtocol) -> String? {
        guard digits.count == 3 || digits.count == 6,
              digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        if digits.count == 6 { return digits.uppercased() }
        return digits.map { "\($0)\($0)" }.joined().uppercased()
    }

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
