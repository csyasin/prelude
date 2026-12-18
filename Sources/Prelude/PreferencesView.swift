import AppKit
import SwiftUI
import PreludeCore

struct PreferencesView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var updater: AppUpdater
    @StateObject private var recorder = ShortcutRecorder()
    @StateObject private var launchAtLogin = LaunchAtLogin()
    @StateObject private var editor = SequenceEditor()
    @State private var editingSequences = false
    private let tabWidth: CGFloat = 106
    private let tabSpacing: CGFloat = 3
    @AppStorage(EdgeLightPreference.enabledKey) private var edgeLightEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveringShortcut = false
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
        .onChange(of: model.active) { _, active in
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
            tab("通用", icon: "slider.horizontal.3", sequences: false)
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
            Label(label, systemImage: icon)
                .font(.system(size: 13, weight: .medium))
                .frame(width: tabWidth, height: 30)
                .foregroundStyle(selected ? .primary : .secondary)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("交互效果")
                effectChoices
            }
            settingsCard("激活与反馈") {
                settingsRow("激活快捷键", icon: "keyboard", detail: recorder.hint) {
                    shortcutControls
                }
                Divider().padding(.leading, 44)
                settingsRow("展开延迟", icon: "timer", detail: "停止输入后展开当前层级，设为 0 立即展开") {
                    ExpansionDelayControl()
                }
                Divider().padding(.leading, 44)
                settingsRow("呼吸灯", icon: "light.beacon.max", detail: "激活时立即点亮屏幕边缘，不受展开延迟影响") {
                    Toggle("显示呼吸灯", isOn: $edgeLightEnabled)
                        .labelsHidden().toggleStyle(.switch)
                        .accessibilityLabel("显示呼吸灯")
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
                settingsRow(updater.versionDescription, icon: "arrow.triangle.2.circlepath", detail: updateStatus) {
                    Button("检查更新…") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                }
                Divider().padding(.leading, 44)
                settingsRow("自动检查更新", icon: "clock", detail: "每天在后台检查，安装更新前会征求你的同意") {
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
            rowIcon(icon)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            controls()
        }
    }

    @ViewBuilder private var shortcutControls: some View {
        if recorder.isRecording {
            HStack(spacing: 6) {
                ForEach(recorder.modifiers, id: \.self) { keycap(Image(systemName: $0)) }
                HStack(spacing: 6) {
                    if recorder.modifiers.isEmpty {
                        Circle().frame(width: 6, height: 6)
                        Text("录入中").font(.system(size: 12, weight: .medium))
                    } else {
                        Image(systemName: "ellipsis")
                    }
                }
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Color.accentColor.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 24)
            }
            .contentShape(Rectangle())
            .onTapGesture { recorder.cancel() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("取消录入")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { recorder.cancel() }
            .help("取消录入（Esc）")
            .onDisappear { recorder.cancel() }
        } else {
            Button {
                hoveringShortcut = false
                recorder.start { leader in
                    do { try model.setActivationHotkey(leader) }
                    catch { errorTitle = "无法设置快捷键"; errorMessage = error.localizedDescription }
                }
            } label: {
                HStack(spacing: 6) {
                    ForEach(model.activationHotkey.modifiers, id: \.self) { keycap(Image(systemName: $0)) }
                    keycap(KeycapLabel(label: model.activationHotkey.keyDisplay))
                }
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoveringShortcut = $0 }
            .help("点击录入新的快捷键")
            .accessibilityLabel("修改激活快捷键")
            .accessibilityValue(model.activationHotkey.accessibilityDisplay)
            if model.usesCustomHotkey {
                Button {
                    do { try model.resetActivationHotkey() }
                    catch { errorTitle = "无法设置快捷键"; errorMessage = error.localizedDescription }
                } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("恢复默认快捷键")
                .accessibilityLabel("恢复默认快捷键")
            }
        }
    }

    private func keycap(_ content: some View) -> some View {
        let highlighted = hoveringShortcut || recorder.isRecording
        return content
            .modifier(RoundedKeycap(highlighted: highlighted, outlined: true))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: highlighted)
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
    private func rowIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .regular))
            .foregroundStyle(.secondary).frame(width: 30)
    }

    @ViewBuilder private var effectChoices: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 16) { choices }
        } else { choices }
    }
    private var choices: some View {
        HStack(spacing: 16) {
            ForEach(InteractionEffect.allCases) { effect in
                Button { model.setInteractionEffect(effect) } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        miniature(effect)
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(effect.title).font(.system(size: 14, weight: .semibold))
                                Text(effect.description)
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: model.interactionEffect == effect ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(model.interactionEffect == effect ? Color.accentColor : Color.secondary.opacity(0.4))
                                .font(.system(size: 18))
                        }
                    }
                    .padding(14)
                    .contentShape(RoundedRectangle(cornerRadius: 20))
                    .modifier(EffectChoiceGlass(selected: model.interactionEffect == effect))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(effect.title)
                .accessibilityAddTraits(model.interactionEffect == effect ? .isSelected : [])
            }
        }
    }

    private var miniatureRows: some View {
        ForEach(0..<2) { index in
            HStack(spacing: 6) {
                Image(systemName: index == 0 ? "folder.fill" : "bolt.fill")
                    .font(.system(size: 7))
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
                .padding(10).background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(.white.opacity(0.35)).frame(width: 20, height: 3)
                    miniatureRows
                }
                .padding(9)
                .background(.black, in: RoundedRectangle(cornerRadius: 10))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding([.trailing, .bottom], 9)
            }
        }
        .frame(height: 106)
        .accessibilityHidden(true)
    }
}

private struct ExpansionDelayControl: View {
    @AppStorage(AppModel.expansionDelayKey) private var delay = AppModel.defaultExpansionDelay
    @State private var draft = ""
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: 5) {
            adjustButton(increasing: false)
            TextField("展开延迟", text: $draft)
                .labelsHidden()
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .multilineTextAlignment(.trailing)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .frame(width: 44)
                .focused($editing)
                .accessibilityLabel("展开延迟（毫秒）")
                .onAppear { draft = String(delay) }
                .onChange(of: draft) { previous, value in
                    guard !value.isEmpty else { return }
                    guard value.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(value) else {
                        draft = previous
                        return
                    }
                    delay = number
                }
                .onChange(of: editing) { _, focused in
                    if !focused { draft = String(delay) }
                }
                .onSubmit { editing = false }
            Text("毫秒").font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.trailing, 6)
            adjustButton(increasing: true)
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(editing ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: editing ? 1.5 : 1)
                .allowsHitTesting(false)
        }
    }

    private func adjustButton(increasing: Bool) -> some View {
        let step = 50
        return Button {
            editing = false
            let value = increasing ? delay + step : max(0, delay - step)
            delay = value
            draft = String(value)
        } label: {
            Image(systemName: increasing ? "plus" : "minus")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 26, height: 26)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .disabled(increasing ? delay > Int.max - step : delay == 0)
        .accessibilityLabel(increasing ? "增加 50 毫秒" : "减少 50 毫秒")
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

@MainActor
private final class ShortcutRecorder: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var modifiers: [String] = []
    @Published private var warning: String?
    private var monitor: Any?
    private var resignObserver: NSObjectProtocol?

    var hint: String {
        warning ?? (isRecording ? "按下新的组合键，按 Esc 取消" : "按下快捷键唤醒 Prelude")
    }

    func start(onChange: @escaping (Leader) -> Void) {
        guard !isRecording else { return }
        // The click can arrive before an accessory app has a key window.
        let window = NSApp.currentEvent?.window ?? NSApp.keyWindow
        isRecording = true
        // Listen only while this window is recording, before menu shortcuts fire.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel() }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]) {
            [weak self, weak window] event in
            guard let self else { return event }
            guard event.type == .flagsChanged || event.type == .keyDown,
                  window == nil || event.window == nil || event.window === window else {
                self.cancel()
                return event
            }
            self.modifiers = Leader.modifiers(for: event.modifierFlags)
            self.warning = nil
            guard event.type == .keyDown else { return event }
            guard !event.isARepeat else { return nil }
            if event.keyCode == 53 {
                self.cancel()
                return nil
            }
            guard let key = KeyNames.codes.first(where: { $0.value == UInt32(event.keyCode) })?.key else {
                self.warning = "暂不支持这个按键，请换一个"
                return nil
            }
            let candidate = Leader(key: key, modifiers: self.modifiers)
            guard !self.modifiers.isEmpty || candidate.isFunctionKey else {
                self.warning = "请同时按住 ⌃、⌥、⇧ 或 ⌘"
                return nil
            }
            self.cancel()
            onChange(candidate)
            return nil
        }
    }

    func cancel() {
        guard isRecording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        monitor = nil
        resignObserver = nil
        modifiers = []
        warning = nil
        isRecording = false
    }
}
