import SwiftUI

struct ShortcutControl: View {
    let settings: ShortcutSettings
    let recorder: ShortcutRecorder
    let onError: (Error) -> Void

    var body: some View {
        HStack(spacing: 0) {
            if recorder.isRecording {
                Button(action: recorder.cancel) {
                    HStack(spacing: 4) {
                        if recorder.modifiers.isEmpty {
                            Circle().frame(width: 6, height: 6)
                            Text("录入中").font(.system(size: 12, weight: .medium))
                        } else {
                            ForEach(recorder.modifiers, id: \.self) {
                                HugeIcon($0.iconName, size: 16)
                            }
                            HugeIcon("more-horizontal", size: 16)
                        }
                    }
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .trailing) {
                        HugeIcon("cancel-circle", size: 16).foregroundStyle(.secondary).frame(width: 30)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("取消录入")
                .help("取消录入（Esc）")
                .onDisappear { recorder.cancel() }
            } else {
                Button {
                    recorder.start { leader in
                        do { try settings.setLeader(leader) }
                        catch { onError(error) }
                    }
                } label: {
                    let shortcut = settings.leader
                    let compact = shortcut.modifiers.count == 4
                    HStack(spacing: compact ? 2 : 4) {
                        ForEach(shortcut.modifiers, id: \.self) {
                            HugeIcon($0.iconName, size: compact ? 14 : 16)
                        }
                        KeycapLabel(label: shortcut.keyDisplay)
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .help("点击录入新的快捷键")
                .accessibilityLabel("修改激活快捷键")
                .accessibilityValue(settings.leader.accessibilityDisplay)
                if settings.custom {
                    Button {
                        do { try settings.setLeader(nil) }
                        catch { onError(error) }
                    } label: {
                        HugeIcon("undo-02", size: 16)
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 32)
                            .contentShape(Rectangle())
                    }
                    .help("恢复默认快捷键")
                    .accessibilityLabel("恢复默认快捷键")
                }
            }
        }
        .buttonStyle(.plain)
        .modifier(SettingsControlFrame(focused: recorder.isRecording, interactive: true))
    }
}
