import AppKit
import Carbon
import PreludeCore

enum ShortcutModifier: String, CaseIterable {
    case control, option, shift, command

    var displayName: String { rawValue.capitalized }

    var flag: NSEvent.ModifierFlags {
        switch self {
        case .control: .control
        case .option: .option
        case .shift: .shift
        case .command: .command
        }
    }

    var carbonFlag: UInt32 {
        switch self {
        case .control: UInt32(controlKey)
        case .option: UInt32(optionKey)
        case .shift: UInt32(shiftKey)
        case .command: UInt32(cmdKey)
        }
    }

    var iconName: String {
        switch self {
        case .control: "chevron-up"
        case .shift: "arrow-up-big"
        case .command, .option: rawValue
        }
    }

    var symbol: String {
        switch self {
        case .control: "⌃"
        case .option: "⌥"
        case .shift: "⇧"
        case .command: "⌘"
        }
    }
}

struct Leader: Equatable {
    let key: String
    let modifiers: [ShortcutModifier]
    let modifierFlags: NSEvent.ModifierFlags

    init(key: String = "space", modifiers: [ShortcutModifier] = [.control]) {
        self.key = key
        self.modifiers = modifiers
        modifierFlags = modifiers.reduce(into: []) { $0.insert($1.flag) }
    }

    static func modifiers(for flags: NSEvent.ModifierFlags) -> [ShortcutModifier] {
        ShortcutModifier.allCases.filter { flags.contains($0.flag) }
    }

    var opensPreferences: Bool { key == "," && modifierFlags == .command }

    var isValid: Bool {
        !opensPreferences && KeyNames.codes[key] != nil && Set(modifiers).count == modifiers.count &&
            (!modifiers.isEmpty || isFunctionKey)
    }

    static let tabSymbol = "⇥"

    var keyDisplay: String {
        ["space": "Space", "return": "↩", "tab": Leader.tabSymbol, "backspace": "⌫", "escape": "Esc",
         "up": "↑", "down": "↓", "left": "←", "right": "→"][key] ?? key.uppercased()
    }

    private var modifierDisplay: String {
        ShortcutModifier.allCases.filter { modifiers.contains($0) }.map(\.symbol).joined()
    }

    var display: String {
        modifierDisplay + (key == "space" || key == "tab" ? keyDisplay : key.uppercased())
    }

    var accessibilityDisplay: String {
        modifierDisplay + (["space": " 空格键", "tab": " Tab 键"][key] ?? key.uppercased())
    }

    var isFunctionKey: Bool { (1...20).contains { key == "f\($0)" } }
}

enum KeyNames {
    static let codes: [String: UInt32] = [
        "a":0,"s":1,"d":2,"f":3,"h":4,"g":5,"z":6,"x":7,"c":8,"v":9,"b":11,
        "q":12,"w":13,"e":14,"r":15,"y":16,"t":17,"1":18,"2":19,"3":20,"4":21,
        "6":22,"5":23,"=":24,"9":25,"7":26,"-":27,"8":28,"0":29,
        "]":30,"o":31,"u":32,"[":33,"i":34,"p":35,"return":36,"l":37,"j":38,
        "'":39,"k":40,";":41,"\\":42,",":43,"/":44,"n":45,"m":46,".":47,"tab":48,
        "space":49,"`":50,"backspace":51,"escape":53,
        "f1":122,"f2":120,"f3":99,"f4":118,"f5":96,"f6":97,"f7":98,"f8":100,
        "f9":101,"f10":109,"f11":103,"f12":111,"f13":105,"f14":107,"f15":113,
        "f16":106,"f17":64,"f18":79,"f19":80,"f20":90,
        "left":123,"right":124,"down":125,"up":126
    ]

    static let names = Dictionary(uniqueKeysWithValues: codes.map { ($1, $0) })
}
