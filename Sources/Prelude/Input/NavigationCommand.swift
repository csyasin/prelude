import AppKit
import Carbon

extension NSEvent {
    private var shortcutFlags: ModifierFlags {
        modifierFlags.intersection([.command, .control, .option, .shift])
    }

    var opensPreferences: Bool {
        type == .keyDown && keyCode == kVK_ANSI_Comma && shortcutFlags == .command
    }

    func navigationCommand(leader: Leader, continuous: ShortcutModifier,
                           isBound: (String) -> Bool) -> NavigationCommand? {
        guard type == .keyDown else { return nil }
        if opensPreferences { return .preferences }
        switch Int(keyCode) {
        case kVK_Escape: return .dismiss
        case kVK_Delete, kVK_ForwardDelete: return .back
        case kVK_Tab: return nil
        default: break
        }

        // The leader's modifiers may still be down during a fast sequence.
        let flags = shortcutFlags
        let allowed = leader.modifierFlags.union([.shift, continuous.flag])
        guard !isARepeat, flags.isSubset(of: allowed) else { return nil }
        let keepOpen = flags.contains(continuous.flag)
        if !keepOpen, flags == leader.modifierFlags, UInt32(keyCode) == KeyNames.codes[leader.key] {
            return nil
        }

        // Prefer a literal shifted binding (such as @) to its physical key.
        guard var key = charactersIgnoringModifiers?.lowercased(), key.count == 1 else { return nil }
        if keepOpen, continuous == .shift, !isBound(key),
           let unshifted = characters(byApplyingModifiers: [])?.lowercased(), unshifted.count == 1 {
            key = unshifted
        }
        return .key(key, keepOpen: keepOpen)
    }
}

enum NavigationCommand: Equatable {
    case preferences, dismiss, back
    case key(String, keepOpen: Bool)
}
