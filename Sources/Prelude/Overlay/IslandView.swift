import SwiftUI
import PreludeCore

struct IslandView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var contentVisible = false
    @State private var layoutSize = CGSize(width: 340, height: 200)

    private var warningHeight: CGFloat {
        model.files.reloadWarning == nil ? 0 : MenuWarning.height + IslandMenuLayout.menuGap
    }

    private func targetSize(_ menu: IslandMenuLayout) -> CGSize {
        if model.files.blockingError != nil {
            let metrics = model.islandMetrics
            return CGSize(width: max(metrics.notchWidth, min(430, metrics.maximumWidth)),
                          height: contentTopInset + 130)
        }
        let height = model.islandMetrics.bandHeight + IslandMenuLayout.menuGap + menu.grid.height + IslandMenuLayout.bottomInset
        return CGSize(width: menu.width, height: height + warningHeight)
    }

    private var horizontalContentPadding: CGFloat {
        model.files.blockingError == nil ? IslandMenuLayout.sideInset : 26
    }

    // Keeping the same diagonal inset as the original 14/24 pt circular corners
    // takes about 1.84 times the span. Extend only the top edge past the menu.
    private let menuEdgeInset: CGFloat = 14
    private let shoulderRadius: CGFloat = 26
    private var bottomContentPadding: CGFloat {
        model.files.blockingError == nil ? IslandMenuLayout.bottomInset : 20
    }

    private var contentTopInset: CGFloat {
        guard model.files.blockingError != nil else { return 0 }
        if model.islandMetrics.hasNotch { return model.islandMetrics.notchDepth + 8 }
        return 14
    }

    // End inside the hardware cutout, above its bottom corners. The safe-area
    // rectangle describes a bounding box, not the actual rounded camera shape.
    private var closedSize: CGSize {
        let metrics = model.islandMetrics
        return CGSize(width: metrics.hasNotch ? max(1, metrics.notchWidth - 24) : metrics.notchWidth,
                      height: metrics.hasNotch ? max(1, metrics.notchDepth - 12) : metrics.notchDepth)
    }

    private var silhouette: IslandSilhouette {
        IslandSilhouette(
            topRadius: expanded ? shoulderRadius : 0,
            bottomRadius: expanded ? 44 : (model.islandMetrics.hasNotch ? 8 : 6)
        )
    }

    private var shellSize: CGSize {
        guard expanded else { return closedSize }
        return CGSize(width: layoutSize.width + 2 * (shoulderRadius - menuEdgeInset), height: layoutSize.height)
    }

    private var menuLayout: IslandMenuLayout {
        var metrics = model.islandMetrics
        metrics.availableRowsHeight = max(0, metrics.availableRowsHeight - warningHeight)
        return model.page.islandLayout(for: metrics)
    }

    var body: some View {
        let menu = menuLayout
        let size = targetSize(menu)
        ZStack(alignment: .top) {
            Color.clear
            island(menu)
                .modifier(InvalidKeyFeedback(count: model.navigation.invalidCount))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        // Animate the parent placement and shell together, keeping the notch centered.
        .onChange(of: size) { _, newSize in
            guard model.navigation.active else { return }
            withAnimation(reduceMotion || !expanded ? nil : .snappy(duration: 0.24, extraBounce: 0)) {
                layoutSize = newSize
            }
        }
        .onAppear { if model.navigation.presented { openIsland(size) } }
        .onChange(of: model.navigation.id) { _, _ in
            if model.navigation.presented { openIsland(size) }
            else { model.overlays.finishHiding(presentationID: model.navigation.id) }
        }
        .onChange(of: model.navigation.active) { _, active in
            if !active { closeIsland() }
        }
    }

    private func island(_ menu: IslandMenuLayout) -> some View {
        // Keep the content at its destination size throughout the reveal. Only
        // the mask changes size, so labels never squeeze into the closed notch.
        silhouette
            .fill(.black)
            .shadow(color: .black.opacity(expanded ? 0.22 : 0), radius: 12, y: 5)
            .frame(width: shellSize.width, height: shellSize.height)
            .overlay(alignment: .top) {
                Group {
                    if let error = model.files.blockingError {
                        errorContent(error)
                            .transition(.opacity)
                    } else {
                        navigationContent(menu)
                            .transition(.opacity)
                    }
                }
                .padding(.top, contentTopInset)
                .padding(.horizontal, horizontalContentPadding)
                .padding(.bottom, bottomContentPadding)
                .frame(width: layoutSize.width, height: layoutSize.height, alignment: .top)
                .blur(radius: contentVisible || reduceMotion ? 0 : 3)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible || reduceMotion ? 0 : -4)
                .frame(width: shellSize.width, height: shellSize.height, alignment: .top)
                .clipShape(silhouette)
            }
            // Without a camera housing to hide in, the closed shell would
            // pop in and linger as a black tab; fade it with the shell.
            .opacity(expanded || model.islandMetrics.hasNotch ? 1 : 0)
            .accessibilityElement(children: .contain)
    }

    private func navigationContent(_ menu: IslandMenuLayout) -> some View {
        VStack(spacing: IslandMenuLayout.menuGap) {
            notchBand(menu)
            if let warning = model.files.reloadWarning { MenuWarning(message: warning) }
            KeyOptionGrid(grid: menu.grid, width: menu.width - 2 * IslandMenuLayout.sideInset, icons: model.page.icons)
                .modifier(MenuLevelTransition(model.navigation))
        }
    }

    private func notchBand(_ menu: IslandMenuLayout) -> some View {
        let hasNotch = model.islandMetrics.hasNotch
        let route = menu.breadcrumbs
        return HStack(spacing: menu.centerGap) {
            MenuWordmark()
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            MenuBreadcrumbs(route: route)
                .modifier(MenuLevelTransition(model.navigation))
                .frame(minWidth: 0, maxWidth: .infinity, alignment: hasNotch ? .center : .trailing)
                .clipped()
        }
        // Follow the animated shell width so neither side jumps ahead of the mask.
        .frame(width: max(0, layoutSize.width - 2 * IslandMenuLayout.sideInset), height: model.islandMetrics.bandHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((["Prelude"] + model.page.labels).joined(separator: "，"))
    }

    private func errorContent(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            HugeIcon("alert-circle", size: 19)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 5) {
                Text("配置需要修正")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.52))
                    .lineLimit(3)
                Text("⌘, 打开偏好设置")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.accentColor.opacity(0.65))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func openIsland(_ size: CGSize) {
        guard !expanded else { return }
        layoutSize = size
        withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.88)) {
            expanded = true
        }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.11).delay(0.085)) {
            contentVisible = true
        }
    }

    private func closeIsland() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.07)) {
            contentVisible = false
        }
        let presentationID = model.navigation.id
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.22), completionCriteria: .removed) {
            expanded = false
        } completion: {
            model.overlays.finishHiding(presentationID: presentationID)
        }
    }
}
