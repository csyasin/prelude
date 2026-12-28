import SwiftUI

struct InteractionEffectPicker: View {
    let selected: InteractionEffect
    let select: (InteractionEffect) -> Void

    @ViewBuilder var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 16) { choices }
        } else { choices }
    }

    private var choices: some View {
        HStack(spacing: 16) {
            ForEach(InteractionEffect.allCases) { effect in
                let isSelected = selected == effect
                Button { select(effect) } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        miniature(effect)
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(effect.title).font(.system(size: 14, weight: .semibold))
                                Text(effect.description)
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            HugeIcon(isSelected ? "checkmark-circle-02" : "circle", size: 20)
                                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
                        }
                    }
                    .padding(14)
                    .contentShape(RoundedRectangle(cornerRadius: 20))
                    .modifier(EffectChoiceGlass(selected: isSelected))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(effect.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var miniatureRows: some View {
        ForEach(0..<2) { index in
            HStack(spacing: 6) {
                HugeIcon(index == 0 ? "folder-01" : "flash", size: 9)
                    .foregroundStyle(index == 0 ? Color.cyan : Color.orange)
                    .frame(width: 10, height: 10)
                Capsule().fill(.white.opacity(0.55)).frame(width: 35, height: 3)
                RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.25)).frame(width: 8, height: 7)
            }
        }
    }

    private func miniature(_ effect: InteractionEffect) -> some View {
        ZStack(alignment: effect == .island ? .top : .bottom) {
            RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Color(red: 0.13, green: 0.19, blue: 0.27), Color(red: 0.28, green: 0.33, blue: 0.39)], startPoint: .topLeading, endPoint: .bottomTrailing))
            if effect == .island {
                VStack(spacing: 6) {
                    Capsule().fill(.white.opacity(0.2)).frame(width: 26, height: 3)
                    miniatureRows
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 16)
                .background(.black, in: IslandSilhouette(topRadius: 6, bottomRadius: 18))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(.white.opacity(0.35)).frame(width: 20, height: 3)
                    miniatureRows
                }
                .padding(9)
                .background(.black, in: SquircleRectangle(cornerRadius: 18))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding([.trailing, .bottom], 9)
            }
        }
        .frame(height: 106)
        .accessibilityHidden(true)
    }
}

private struct EffectChoiceGlass: ViewModifier {
    let selected: Bool

    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        if #available(macOS 26.0, *) {
            let tint = selected ? Color.accentColor.opacity(0.16) : .clear
            content.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}
