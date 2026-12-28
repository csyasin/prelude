import AppKit
import SwiftUI
import PreludeCore

struct HUDView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var closeTask: Task<Void, Never>?
    private let panelShape = SquircleRectangle(cornerRadius: 44)

    var body: some View {
        GeometryReader { geometry in
            let edgeMargin = (max(24, min(48, geometry.size.width * 0.025)) + 16) / 2
            let available = CGSize(width: max(0, geometry.size.width - edgeMargin * 2),
                                   height: max(0, geometry.size.height - edgeMargin * 2))
            commandContent(available: available)
                .foregroundStyle(.white)
                .padding([.bottom, .trailing], edgeMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .opacity(visible ? 1 : 0)
                .animation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0), value: model.navigation.path)
        }
        // A new session gets a fresh HUD. A fast action can finish before
        // SwiftUI mounts it, in which case there is no fade-out to wait for.
        .onAppear {
            if model.navigation.presented { open() }
            else { model.overlays.finishHiding(presentationID: model.navigation.id) }
        }
        .onChange(of: model.navigation.active) { _, active in if !active { close() } }
        .onDisappear { closeTask?.cancel() }
    }

    private func commandContent(available: CGSize) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if let error = model.files.blockingError {
                VStack(alignment: .leading, spacing: 8) {
                    Text("配置需要修正").font(.system(size: 20, weight: .medium))
                    Text(error).font(.system(size: 14)).lineLimit(5)
                    Text("⌘, 打开偏好设置").font(.system(size: 12)).foregroundStyle(Color.accentColor)
                }
                .padding(16)
                .frame(maxWidth: min(460, available.width), alignment: .leading)
                .background(Color(red: 0.12, green: 0.13, blue: 0.15), in: panelShape)
            } else {
                let reserved = model.files.reloadWarning == nil ? 0 : MenuWarning.height + HUDMenuLayout.spacing
                let size = CGSize(width: available.width, height: max(0, available.height - reserved))
                navigationPanel(model.page.hudLayout(available: size))
                    .modifier(InvalidKeyFeedback(count: model.navigation.invalidCount))
            }
        }
    }

    private func navigationPanel(_ menu: HUDMenuLayout) -> some View {
        VStack(spacing: HUDMenuLayout.spacing) {
            HStack(spacing: 16) {
                MenuWordmark().fixedSize()
                MenuBreadcrumbs(route: menu.breadcrumbs)
                    .modifier(MenuLevelTransition(model.navigation))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .clipped()
            }
            .frame(height: HUDMenuLayout.headerHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel((["Prelude"] + model.page.labels).joined(separator: "，"))

            if let warning = model.files.reloadWarning { MenuWarning(message: warning) }
            KeyOptionGrid(grid: menu.grid, width: menu.width - 2 * HUDMenuLayout.inset,
                          icons: model.page.icons, roundedKeys: true)
                .modifier(MenuLevelTransition(model.navigation))
        }
        .padding(.horizontal, HUDMenuLayout.inset)
        .padding(.top, HUDMenuLayout.inset)
        .padding(.bottom, HUDMenuLayout.bottomInset)
        .frame(width: menu.width)
        .environment(\.colorScheme, .dark)
        .clipShape(panelShape)
        .background {
            panelShape.fill(.black)
                .overlay(panelShape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 5)
        }
    }

    private func open() {
        closeTask?.cancel()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { visible = true }
    }

    private func close() {
        closeTask?.cancel()
        let id = model.navigation.id
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { visible = false }
        closeTask = Task { @MainActor in
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(240)) }
            guard !Task.isCancelled else { return }
            model.overlays.finishHiding(presentationID: id)
        }
    }
}
