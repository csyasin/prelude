import AppKit
import SwiftUI
import PreludeCore

struct SequenceInspector: View {
    @SwiftUI.Binding var item: SequenceEntry

    var body: some View {
        ScriptField(text: $item.script)
            .frame(maxWidth: .infinity)
            .frame(height: ScriptField.lineHeight * 2)
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Shell code must never receive rich paste, smart quotes or automatic substitutions.
private struct ScriptField: NSViewRepresentable {
    static let lineHeight: CGFloat = 25
    @SwiftUI.Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.autohidesScrollers = true
        view.drawsBackground = false
        view.isRichText = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.allowsUndo = true
        view.font = .monospacedSystemFont(ofSize: 17, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = Self.lineHeight
        view.defaultParagraphStyle = paragraph
        view.typingAttributes[.paragraphStyle] = paragraph
        view.textColor = .labelColor
        view.setAccessibilityLabel("脚本")
        view.delegate = context.coordinator
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
        view.string = text
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: SwiftUI.Binding<String>
        init(text: SwiftUI.Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { text.wrappedValue = view.string }
        }
    }
}
