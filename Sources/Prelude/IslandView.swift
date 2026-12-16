import SwiftUI
import PreludeCore

private let islandInk = Color.black

/// A shallow attachment to the top screen edge, with or without a hardware
/// notch. The corners morph with the shell, not its text.
private struct IslandSilhouette: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let shoulder = min(topRadius, rect.height / 2)
        let left = rect.minX + shoulder
        let right = rect.maxX - shoulder
        let radius = min(bottomRadius, (right - left) / 2, (rect.height - shoulder) / 2)
        let k: CGFloat = 0.55228475
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addCurve(to: CGPoint(x: right, y: rect.minY + shoulder),
                      control1: CGPoint(x: rect.maxX - shoulder * k, y: rect.minY),
                      control2: CGPoint(x: right, y: rect.minY + shoulder * (1 - k)))
        path.addLine(to: CGPoint(x: right, y: rect.maxY - radius))
        path.addCurve(to: CGPoint(x: right - radius, y: rect.maxY),
                      control1: CGPoint(x: right, y: rect.maxY - radius * (1 - k)),
                      control2: CGPoint(x: right - radius * (1 - k), y: rect.maxY))
        path.addLine(to: CGPoint(x: left + radius, y: rect.maxY))
        path.addCurve(to: CGPoint(x: left, y: rect.maxY - radius),
                      control1: CGPoint(x: left + radius * (1 - k), y: rect.maxY),
                      control2: CGPoint(x: left, y: rect.maxY - radius * (1 - k)))
        path.addLine(to: CGPoint(x: left, y: rect.minY + shoulder))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY),
                      control1: CGPoint(x: left, y: rect.minY + shoulder * (1 - k)),
                      control2: CGPoint(x: rect.minX + shoulder * k, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct IslandView: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var contentVisible = false
    @State private var layoutSize = CGSize(width: 340, height: 200)

    private var toastLayout: ToastLayout {
        ToastLayout.measure(message: model.toast?.message ?? "", hasIcon: model.toast?.type != nil,
                            minimumWidth: max(270, model.islandMetrics.notchWidth),
                            maximumWidth: model.islandMetrics.maximumToastWidth,
                            horizontalPadding: horizontalContentPadding)
    }

    private func targetSize(_ menu: IslandMenuLayout) -> CGSize {
        if model.completing {
            let toast = toastLayout
            return CGSize(width: toast.width, height: contentTopInset + toast.contentHeight + visibleSidePadding)
        }
        if model.configError != nil {
            let metrics = model.islandMetrics
            return CGSize(width: max(metrics.notchWidth, min(430, metrics.maximumWidth)),
                          height: contentTopInset + 130)
        }
        let height = notchBandHeight + menuGap + CGFloat(menu.rowCount) * IslandMenuLayout.rowHeight + navigationBottomPadding
        return CGSize(width: menu.width, height: height)
    }

    private var horizontalContentPadding: CGFloat {
        model.completing || model.configError == nil ? IslandMenuLayout.sideInset : 26
    }

    private var visibleSidePadding: CGFloat {
        horizontalContentPadding - 14
    }

    private var notchBandHeight: CGFloat {
        model.islandMetrics.hasNotch ? model.islandMetrics.notchDepth : 32
    }

    private let menuGap: CGFloat = 4

    private var navigationBottomPadding: CGFloat {
        let rowInset = (IslandMenuLayout.rowHeight - IslandMenuLayout.iconSize) / 2
        return max(0, visibleSidePadding - rowInset)
    }

    private var bottomContentPadding: CGFloat {
        if model.completing { return visibleSidePadding }
        return model.configError == nil ? navigationBottomPadding : 20
    }

    private var contentTopInset: CGFloat {
        guard model.completing || model.configError != nil else { return 0 }
        if model.islandMetrics.hasNotch { return model.islandMetrics.notchDepth + 8 }
        return model.completing ? visibleSidePadding : 14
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
            topRadius: expanded ? 14 : 0,
            bottomRadius: expanded ? 24 : (model.islandMetrics.hasNotch ? 8 : 6)
        )
    }

    var body: some View {
        let metrics = model.islandMetrics
        let menu = IslandMenuLayout(options: model.menuOptions, notchWidth: metrics.hasNotch ? metrics.notchWidth : 0,
                                    maximumWidth: metrics.maximumWidth, route: model.routeLabels)
        let size = targetSize(menu)
        ZStack(alignment: .top) {
            Color.clear
            island(menu)
                .modifier(InvalidKeyFeedback(count: model.invalidCount))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        // Animate the parent placement and shell together, keeping the notch centered.
        .onChange(of: size) { _, newSize in
            guard model.active else { return }
            withAnimation(reduceMotion || !expanded ? nil : .snappy(duration: 0.24, extraBounce: 0)) {
                layoutSize = newSize
            }
        }
        .onChange(of: model.presentationID) { _, _ in
            if model.active { openIsland(size) }
            else { model.overlays.finishHiding(presentationID: model.presentationID) }
        }
        .onChange(of: model.active) { _, active in
            if !active { closeIsland() }
        }
    }

    private func island(_ menu: IslandMenuLayout) -> some View {
        // Keep the content at its destination size throughout the reveal. Only
        // the mask changes size, so labels never squeeze into the closed notch.
        silhouette
            .fill(islandInk)
            .shadow(color: .black.opacity(expanded ? 0.22 : 0), radius: 12, y: 5)
            .frame(width: expanded ? layoutSize.width : closedSize.width,
                   height: expanded ? layoutSize.height : closedSize.height)
            .overlay(alignment: .top) {
                Group {
                    if model.completing {
                        completionContent
                            .transition(.opacity)
                    } else if let error = model.configError {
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
                .frame(width: expanded ? layoutSize.width : closedSize.width,
                       height: expanded ? layoutSize.height : closedSize.height, alignment: .top)
                .clipShape(silhouette)
            }
            // Without a camera housing to hide in, the closed shell would
            // pop in and linger as a black tab; fade it with the shell.
            .opacity(expanded || model.islandMetrics.hasNotch ? 1 : 0)
            .accessibilityElement(children: .contain)
    }

    private func navigationContent(_ menu: IslandMenuLayout) -> some View {
        VStack(spacing: menuGap) {
            notchBand(menu)
            KeyOptionGrid(columns: menu.columns, icons: model.islandIcons)
            // Keep the brand outside the route transition so it never fades between groups.
            .frame(width: menu.width - 2 * IslandMenuLayout.sideInset, alignment: .top)
            .id(model.path)
            .transition(reduceMotion ? .identity : .asymmetric(
                insertion: .opacity.combined(with: .offset(y: 3)).animation(.easeOut(duration: 0.115).delay(0.05)),
                removal: .opacity.animation(.easeOut(duration: 0.055))
            ))
            .animation(reduceMotion || !expanded ? nil : .easeOut(duration: 0.14), value: model.path)
        }
    }

    private func notchBand(_ menu: IslandMenuLayout) -> some View {
        let hasNotch = model.islandMetrics.hasNotch
        let route = menu.breadcrumbs
        return HStack(spacing: menu.centerGap) {
            MenuWordmark()
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            MenuBreadcrumbs(route: route)
            .id(model.path)
            .transition(.opacity)
            .animation(reduceMotion || !expanded ? nil : .easeOut(duration: 0.12), value: model.path)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: hasNotch ? .center : .trailing)
            .clipped()
        }
        // Follow the animated shell width so neither side jumps ahead of the mask.
        .frame(width: layoutSize.width - 2 * IslandMenuLayout.sideInset, height: notchBandHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((["Prelude"] + model.routeLabels).joined(separator: "，"))
    }

    private var toastIcon: (symbol: String, color: Color, label: String)? {
        switch model.toast?.type {
        case .success: return ("checkmark", .green, "成功")
        case .error: return ("xmark", .red, "失败")
        case .warning: return ("exclamationmark", .orange, "警告")
        case .info: return ("info", .blue, "信息")
        case nil: return nil
        }
    }

    private var completionContent: some View {
        HStack(spacing: 11) {
            if let icon = toastIcon {
                ZStack {
                    Circle().fill(icon.color.opacity(0.13)).frame(width: 32, height: 32)
                    Image(systemName: icon.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(icon.color)
                }
            }
            Text(model.toast?.message ?? "")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: toastLayout.textWidth, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([toastIcon?.label, model.toast?.message].compactMap { $0 }.joined(separator: "，"))
    }

    private func errorContent(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.config == nil ? "配置需要修正" : "新配置未生效")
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
        let presentationID = model.presentationID
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.22), completionCriteria: .removed) {
            expanded = false
        } completion: {
            model.overlays.finishHiding(presentationID: presentationID)
        }
    }
}
