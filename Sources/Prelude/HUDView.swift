import AppKit
import SwiftUI
import PreludeCore

struct HUDView: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var closeTask: Task<Void, Never>?

    private func toastWidth(available: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        let textWidth = ((model.toast?.message ?? "") as NSString).size(withAttributes: [.font: font]).width
        return min(available, min(420, max(260, ceil(textWidth) + 59)))
    }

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
                .animation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0), value: model.path)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.completing)
        }
        .onAppear { if model.active { open() } }
        .onChange(of: model.presentationID) { _, _ in open() }
        .onChange(of: model.active) { _, active in if !active { close() } }
        .onDisappear { closeTask?.cancel() }
    }

    private func commandContent(available: CGSize) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if model.completing {
                HStack(spacing: 10) {
                    if let type = model.toast?.type {
                        Image(systemName: type == .success ? "checkmark" : type == .error ? "xmark" : type == .warning ? "exclamationmark" : "info")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 25, height: 25)
                    }
                    Text(model.toast?.message ?? "")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(width: toastWidth(available: available.width), alignment: .leading)
                .background(Color(red: 0.12, green: 0.13, blue: 0.15), in: RoundedRectangle(cornerRadius: 12))
                .transition(.opacity)
            } else if let error = model.configError {
                VStack(alignment: .leading, spacing: 8) {
                    Text("配置需要修正").font(.system(size: 20, weight: .medium))
                    Text(error).font(.system(size: 14)).lineLimit(5)
                    Text("⌘, 打开偏好设置").font(.system(size: 12)).foregroundStyle(Color.accentColor)
                }
                .padding(16)
                .frame(maxWidth: min(460, available.width), alignment: .leading)
                .background(Color(red: 0.12, green: 0.13, blue: 0.15), in: RoundedRectangle(cornerRadius: 12))
            } else {
                navigationPanel(HUDMenuLayout(options: model.menuOptions, route: model.routeLabels, available: available))
                    .modifier(InvalidKeyFeedback(count: model.invalidCount))
            }
        }
    }

    private func navigationPanel(_ menu: HUDMenuLayout) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        // Keep the shell in place while the path and its rows fade together.
        return ZStack(alignment: .bottomTrailing) {
            menuContent(menu)
                .id(model.path)
                .transition(reduceMotion ? .identity : .asymmetric(
                    insertion: .opacity.animation(.easeOut(duration: 0.12).delay(0.055)),
                    removal: .opacity.animation(.easeOut(duration: 0.055))
                ))
        }
        .clipShape(shape)
        .background {
            shape.fill(.black)
                .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 5)
        }
    }

    private func menuContent(_ menu: HUDMenuLayout) -> some View {
        VStack(spacing: HUDMenuLayout.spacing) {
            HStack(spacing: 16) {
                MenuWordmark().fixedSize()
                MenuBreadcrumbs(route: menu.breadcrumbs)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: HUDMenuLayout.headerHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel((["Prelude"] + model.routeLabels).joined(separator: "，"))

            KeyOptionGrid(columns: menu.columns, icons: model.islandIcons, roundedKeys: true)
        }
        .padding(.horizontal, HUDMenuLayout.inset)
        .padding(.top, HUDMenuLayout.inset)
        .padding(.bottom, HUDMenuLayout.bottomInset)
        .frame(width: menu.width)
        .environment(\.colorScheme, .dark)
    }

    private func open() {
        closeTask?.cancel()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { visible = true }
    }

    private func close() {
        closeTask?.cancel()
        let id = model.presentationID
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { visible = false }
        closeTask = Task { @MainActor in
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(240)) }
            guard !Task.isCancelled else { return }
            model.overlays.finishHiding(presentationID: id)
        }
    }
}
