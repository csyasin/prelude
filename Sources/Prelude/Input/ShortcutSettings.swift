import Foundation
import Observation
import PreludeCore

@MainActor @Observable
final class ShortcutSettings {
    private enum Key {
        static let key = "Prelude.activationHotkey.key"
        static let modifiers = "Prelude.activationHotkey.modifiers"
        static let continuous = "Prelude.continuousExecutionModifier"
        static let activationSound = "Prelude.activationSoundEnabled"
    }

    private let defaults: UserDefaults
    private let hotkey: GlobalHotkey?
    private var suspended = false
    private(set) var leader: Leader
    private(set) var custom: Bool
    private(set) var errorMessage: String?
    var continuous: ShortcutModifier {
        didSet { defaults.set(continuous.rawValue, forKey: Key.continuous) }
    }
    var activationSoundEnabled: Bool {
        didSet { defaults.set(activationSoundEnabled, forKey: Key.activationSound) }
    }

    init(defaults: UserDefaults = .standard, preview: Bool) {
        self.defaults = defaults
        hotkey = preview ? nil : GlobalHotkey()
        let preferred = Self.savedLeader(in: defaults)
        leader = preferred ?? Leader()
        custom = preferred != nil
        continuous = defaults.string(forKey: Key.continuous).flatMap(ShortcutModifier.init(rawValue:)) ?? .control
        activationSoundEnabled = defaults.object(forKey: Key.activationSound) as? Bool ?? true
    }

    private static func savedLeader(in defaults: UserDefaults) -> Leader? {
        guard let key = defaults.string(forKey: Key.key),
              let names = defaults.stringArray(forKey: Key.modifiers) else { return nil }
        let modifiers = names.compactMap(ShortcutModifier.init(rawValue:))
        let candidate = Leader(key: key, modifiers: modifiers)
        return modifiers.count == names.count && candidate.isValid ? candidate : nil
    }

    func start(onPress: @escaping () -> Void) {
        hotkey?.onPress = onPress
        do {
            try hotkey?.register(leader)
        } catch {
            guard custom else { errorMessage = error.localizedDescription; return }
            do {
                try setLeader(nil)
                errorMessage = "自定义快捷键不可用，已恢复默认值：\(error.localizedDescription)"
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // Carbon consumes registered shortcuts before the panel sees keyDown.
    // During navigation the same chord can execute a binding at the current level.
    func suspend() {
        suspended = true
        hotkey?.unregister()
    }

    func resume() {
        suspended = false
        do {
            try hotkey?.register(leader)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Register before changing preferences. A failed replacement leaves the
    /// previous shortcut active. Passing nil restores the built-in default.
    func setLeader(_ preferred: Leader?) throws {
        let candidate = preferred ?? Leader()
        guard !candidate.opensPreferences else {
            throw ConfigError("⌘, 已保留用于打开偏好设置，请选择其他激活快捷键。")
        }
        guard candidate.isValid else {
            throw ConfigError("普通按键至少需要一个修饰键。F1–F20 可以单独使用。")
        }
        if !suspended { try hotkey?.register(candidate) }
        if let preferred {
            defaults.set(preferred.key, forKey: Key.key)
            defaults.set(preferred.modifiers.map(\.rawValue), forKey: Key.modifiers)
        } else {
            defaults.removeObject(forKey: Key.key)
            defaults.removeObject(forKey: Key.modifiers)
        }
        leader = candidate
        custom = preferred != nil
        errorMessage = nil
    }
}
