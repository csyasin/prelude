import SwiftUI
import PreludeCore

extension SequenceEntry {
    var displayName: String { name.isEmpty ? (isGroup ? "未命名分组" : "未命名指令") : name }
}

struct SequenceGlyph: View {
    let item: SequenceEntry
    let parentPath: [String]
    let resolver: MenuIcon.Resolver
    let size: CGFloat
    var glyphSize: CGFloat?

    var body: some View {
        let icon = resolver.resolve(name: item.iconName, script: item.isGroup ? nil : item.script)
            ?? .huge(MenuIcon.defaultName(isGroup: item.isGroup))
        ShortcutIcon(icon: icon, tint: item.iconTint(parentPath: parentPath), size: size, glyphSize: glyphSize)
            .accessibilityHidden(true)
    }
}
