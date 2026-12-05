import SwiftUI
import AppKit
import PerchUI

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
        tv.textColor = .white
        tv.insertionPointColor = .white
        tv.font = .systemFont(ofSize: fontSize)
        tv.textContainerInset = NSSize(width: 4, height: 6)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.string = text
        Self.styleTitle(tv, fontSize: fontSize)
        tv.onCommandReturn = { [weak tv] in
            guard let tv, let r = context.coordinator.parent.onCommandReturn(tv.selectedRange().location) else { return }
            tv.string = r.newText
            tv.setSelectedRange(NSRange(location: r.caret, length: 0))
            Self.styleTitle(tv, fontSize: context.coordinator.parent.fontSize)
            context.coordinator.parent.text = r.newText
        }
        DispatchQueue.main.async { if tv.window?.isKeyWindow == true { tv.window?.makeFirstResponder(tv) } }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        let tv = scroll.documentView as! NoteTextViewImpl
        // Never replace the text mid-composition (Hindi, Japanese, Chinese input methods).
        var restyle = false
        if tv.string != text, !tv.hasMarkedText() { tv.string = text; restyle = true }
        if context.coordinator.styledSize != fontSize { tv.font = .systemFont(ofSize: fontSize); restyle = true }
        if restyle { Self.styleTitle(tv, fontSize: fontSize); context.coordinator.styledSize = fontSize }
        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            DispatchQueue.main.async { tv.window?.makeFirstResponder(tv) }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteTextView
        var lastFocusToken: Int
        var styledSize: CGFloat
        init(_ p: NoteTextView) { parent = p; lastFocusToken = p.focusToken; styledSize = p.fontSize }
        func textDidChange(_ n: Notification) {
            guard let tv = n.object as? NSTextView else { return }
            if !tv.hasMarkedText() { NoteTextView.styleTitle(tv, fontSize: parent.fontSize) }
            parent.text = tv.string
        }
    }

    /// The first line shows as a title (larger, semibold); the text itself is unchanged.
    static func styleTitle(_ tv: NSTextView, fontSize: CGFloat) {
        guard let storage = tv.textStorage else { return }
        let all = NSRange(location: 0, length: storage.length)
        let title = Format.noteTitleRange(tv.string)
        let body = NSFont.systemFont(ofSize: fontSize), heading = NSFont.systemFont(ofSize: round(fontSize * 1.3), weight: .semibold)
        storage.beginEditing()
        storage.addAttribute(.font, value: body, range: all)
        if title.length > 0 { storage.addAttribute(.font, value: heading, range: title) }
        storage.endEditing()
        // New text typed on the first line takes the title font; elsewhere, the body font.
        let caret = tv.selectedRange().location
        tv.typingAttributes[.font] = caret <= title.length && (title.length > 0 || caret == 0) ? heading : body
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
