import AppKit
import SwiftUI

struct PreferencesView: View {
    let model: AppModel
    @ObservedObject var updater: AppUpdater
    @State private var recorder = ShortcutRecorder()
    @StateObject private var launchAtLogin = LaunchAtLogin()
    @State private var editor = SequenceEditor()
    @State private var editingSequences = false
    private let tabWidth: CGFloat = 106
    private let tabSpacing: CGFloat = 3
    @AppStorage(EdgeLightPreference.enabledKey) private var edgeLightEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var errorMessage: String?
    @State private var errorTitle = "无法设置快捷键"

    var body: some View {
        VStack(spacing: 0) {
            tabs.padding(.bottom, 14)
            if editingSequences {
                SequenceEditorView(editor: editor, model: model)
            } else {
                ViewThatFits(in: .vertical) {
                    sections.fixedSize(horizontal: false, vertical: true)
                    ScrollView { sections }
                }
            }
        }
        .frame(width: 680)
        .background(.background)
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: model.interactionEffect)
        .onAppear { launchAtLogin.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            editor.save()
        }
        .onChange(of: model.navigation.active) { _, active in
            if active { recorder.cancel() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
        .alert(errorTitle, isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button("好", role: .cancel) { errorMessage = nil } }
        message: { Text(errorMessage ?? "") }
    }

    @ViewBuilder private var tabs: some View {
        let control = HStack(spacing: tabSpacing) {
            tab("通用", icon: "filter-horizontal", sequences: false)
            tab("按键序列", icon: "command", sequences: true)
        }
        .background(alignment: .leading) {
            Capsule().fill(Color.primary.opacity(0.13))
                .frame(width: tabWidth)
                .offset(x: editingSequences ? tabWidth + tabSpacing : 0)
                .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: editingSequences)
                .allowsHitTesting(false)
        }
        .padding(4)
        if #available(macOS 26.0, *) {
            control.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            control.background(.regularMaterial, in: Capsule())
        }
    }

    private func tab(_ label: String, icon: String, sequences: Bool) -> some View {
        let selected = editingSequences == sequences
        return Button {
            recorder.cancel()
            editingSequences = sequences
        } label: {
            Label { Text(label) } icon: { HugeIcon(icon, size: 16) }
                .font(.system(size: 13, weight: .medium))
                .frame(width: tabWidth, height: 30)
                .foregroundStyle(selected ? .primary : .secondary)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var sections: some View {
        @Bindable var shortcuts = model.shortcuts
        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("交互效果")
                InteractionEffectPicker(selected: model.interactionEffect, select: model.setInteractionEffect)
            }
            settingsCard("激活与反馈") {
                settingsRow("激活快捷键", icon: "keyboard", detail: recorder.hint) {
                    ShortcutControl(settings: shortcuts, recorder: recorder) { error in
                        errorTitle = "无法设置快捷键"
                        errorMessage = error.localizedDescription
                    }
                }
                Divider().padding(.leading, 44)
                settingsRow("连续执行", icon: "repeat",
                            detail: "按住 \(model.shortcuts.continuous.displayName) 执行指令后，可在当前层级继续操作") {
                    ContinuousModifierControl(selection: $shortcuts.continuous)
                }
                Divider().padding(.leading, 44)
                settingsRow("展开延迟", icon: "timer-01", detail: "停止输入后展开当前层级，设为 0 立即展开") {
                    ExpansionDelayControl()
                }
                Divider().padding(.leading, 44)
                settingsRow("呼吸灯", icon: "lightbulb", detail: "激活时立即点亮屏幕边缘，不受展开延迟影响") {
                    Toggle("显示呼吸灯", isOn: $edgeLightEnabled)
                        .labelsHidden().toggleStyle(.switch)
                        .accessibilityLabel("显示呼吸灯")
                }
                Divider().padding(.leading, 44)
                settingsRow("激活音效", icon: "volume-high", detail: "使用快捷键唤起 Prelude 时播放提示音") {
                    Toggle("激活音效", isOn: $shortcuts.activationSoundEnabled)
                        .labelsHidden().toggleStyle(.switch)
                        .accessibilityLabel("激活音效")
                }
            }
            settingsCard("启动与更新") {
                settingsRow("开机自启", icon: "power", detail: launchAtLogin.description) {
                    if launchAtLogin.requiresApproval {
                        Button("打开系统设置") { launchAtLogin.openSystemSettings() }
                            .controlSize(.small)
                    }
                    Toggle("开机自启", isOn: Binding(
                        get: { launchAtLogin.isOn },
                        set: { enabled in
                            do { try launchAtLogin.setEnabled(enabled) }
                            catch { errorTitle = "无法设置开机自启"; errorMessage = error.localizedDescription }
                        }
                    ))
                    .labelsHidden().toggleStyle(.switch)
                    .accessibilityLabel("开机自启")
                }
                Divider().padding(.leading, 44)
                settingsRow(updater.versionDescription, icon: "refresh", detail: updateStatus) {
                    Button { updater.checkForUpdates() } label: {
                        Text("检查更新…")
                            .font(.system(size: 13, weight: .medium))
                            .modifier(SettingsControlFrame(interactive: true))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!updater.canCheckForUpdates)
                }
                Divider().padding(.leading, 44)
                settingsRow("自动检查更新", icon: "clock-01", detail: "每天在后台检查，安装更新前会征求你的同意") {
                    Toggle("自动检查更新", isOn: Binding(
                        get: { updater.automaticallyChecksForUpdates },
                        set: { updater.setAutomaticallyChecksForUpdates($0) }
                    ))
                    .labelsHidden().toggleStyle(.switch)
                    .disabled(updater.unavailableReason != nil)
                    .accessibilityLabel("自动检查更新")
                }
            }
        }
        .padding([.horizontal, .bottom], 30)
    }

    private func settingsRow<Controls: View>(_ title: String, icon: String, detail: String,
                                             @ViewBuilder controls: () -> Controls) -> some View {
        HStack(spacing: 14) {
            HugeIcon(icon, size: 20).foregroundStyle(.secondary).frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            controls()
        }
    }

    private func settingsCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(title)
            VStack(alignment: .leading, spacing: 12, content: content)
                .padding(18)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private var updateStatus: String {
        if let reason = updater.unavailableReason { return reason }
        if let version = updater.availableVersion { return "发现新版本 \(version)" }
        if let date = updater.lastUpdateCheckDate {
            return "上次检查：\(date.formatted(date: .abbreviated, time: .shortened))"
        }
        return "尚未检查更新"
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .semibold))
            Spacer()
        }
    }
}
