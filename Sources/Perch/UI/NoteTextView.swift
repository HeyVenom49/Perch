import SwiftUI
import AppKit

/// Plain-text editor; ⌘↩ reports the caret position so the line can become a task.
struct NoteTextView: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var focusToken: Int
    var onCommandReturn: (Int) -> (newText: String, caret: Int)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NoteTextViewImpl.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        let tv = scroll.documentView as! NoteTextViewImpl
        tv.delegate = context.coordinator
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.textColor = NSColor(white: 0.95, alpha: 1)
        tv.insertionPointColor = NSColor(red: 1, green: 0.71, blue: 0.28, alpha: 1)
        tv.font = .systemFont(ofSize: fontSize)
        tv.textContainerInset = NSSize(width: 4, height: 6)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.string = text
        tv.onCommandReturn = { [weak tv] in
            guard let tv, let r = context.coordinator.parent.onCommandReturn(tv.selectedRange().location) else { return }
            tv.string = r.newText
            tv.setSelectedRange(NSRange(location: r.caret, length: 0))
            context.coordinator.parent.text = r.newText
        }
        DispatchQueue.main.async { if tv.window?.isKeyWindow == true { tv.window?.makeFirstResponder(tv) } }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        let tv = scroll.documentView as! NoteTextViewImpl
        // Never replace the text mid-composition (Hindi, Japanese, Chinese input methods).
        if tv.string != text, !tv.hasMarkedText() { tv.string = text }
        if tv.font?.pointSize != fontSize { tv.font = .systemFont(ofSize: fontSize) }
        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            DispatchQueue.main.async { tv.window?.makeFirstResponder(tv) }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteTextView
        var lastFocusToken: Int
        init(_ p: NoteTextView) { parent = p; lastFocusToken = p.focusToken }
        func textDidChange(_ n: Notification) {
            guard let tv = n.object as? NSTextView else { return }
            parent.text = tv.string
        }
    }
}

final class NoteTextViewImpl: NSTextView {
    var onCommandReturn: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), event.keyCode == 36 || event.keyCode == 76 {
            onCommandReturn?()
            return
        }
        super.keyDown(with: event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), event.keyCode == 36 || event.keyCode == 76, window?.firstResponder === self {
            onCommandReturn?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
