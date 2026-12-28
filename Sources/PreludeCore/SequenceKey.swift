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
