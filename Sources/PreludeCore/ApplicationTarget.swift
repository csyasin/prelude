import Foundation

/// Recognize literal app launches for icon lookup only. The original action is
/// always executed verbatim by ActionRunner, never by the icon resolver.
public enum ApplicationTarget: Hashable {
    case bundleID(String)
    case name(String)
    case path(String)
    case scheme(String)

    private static let launch = try! NSRegularExpression(
        pattern: #"^(?:/usr/bin/)?open\s+(?:-[gnjFSW]+\s+)*(?:(-[ab])\s+)?(?:"([^"$`]+)"|'([^']+)'|((?:\\ |[^\s"'\\$;&|`<>])+))\s*$"#
    )

    public init?(script: String) {
        let command = script.trimmingCharacters(in: .whitespaces)
        guard command.hasPrefix("open") || command.hasPrefix("/usr/bin/open") else { return nil }
        guard let match = Self.launch.firstMatch(in: command, range: NSRange(command.startIndex..., in: command)) else { return nil }
        func field(_ index: Int) -> String? {
            Range(match.range(at: index), in: command).map { String(command[$0]) }
        }
        guard let target = field(2) ?? field(3) ?? field(4)?.replacingOccurrences(of: "\\ ", with: " ") else { return nil }
        if field(1) == "-b" {
            self = .bundleID(target)
        } else if target.lowercased().hasSuffix(".app") && (target.hasPrefix("/") || target.hasPrefix("~/")) {
            self = .path((target as NSString).expandingTildeInPath)
        } else if field(1) == "-a", !target.contains("/") {
            self = .name(target)
        } else if field(1) == nil, let url = URL(string: target), let scheme = url.scheme?.lowercased(),
                  !["http", "https", "file"].contains(scheme),
                  ["\(scheme)://", "\(scheme)://open"].contains(target.lowercased()) {
            // A deep link to an individual command is an action, not an app launch.
            self = .scheme(scheme)
        } else {
            return nil
        }
    }
}
