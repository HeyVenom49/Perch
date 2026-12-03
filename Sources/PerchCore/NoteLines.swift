import Foundation

public enum NoteLines {
    /// The range of the line containing the caret (UTF-16 offset, as NSTextView reports), excluding its newline.
    public static func lineRange(in text: String, utf16Offset: Int) -> Range<String.Index> {
        let ns = text as NSString
        let loc = max(0, min(utf16Offset, ns.length))
        var start = 0, end = 0, contentsEnd = 0
        ns.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: loc, length: 0))
        let r = Range(NSRange(location: start, length: contentsEnd - start), in: text)!
        return r
    }

    private static let prefixes = ["- [ ] ", "[ ] ", "- ", "* ", "• "]

    /// Task title from a note line, stripping one leading bullet/checkbox; nil if nothing remains.
    public static func taskTitle(fromLine line: String) -> String? {
        var s = line.trimmingCharacters(in: .whitespaces)
        for p in prefixes {
            let bare = p.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix(p) { s.removeFirst(p.count); break }
            if s == bare { s = ""; break }
        }
        return TaskQueries.normalizedTitle(s)
    }
}

extension PlannerStore {
    public func note(for day: DayKey) -> String {
        data.notes.first { $0.day == day }?.text ?? ""
    }

    /// Debounced: typing doesn't rewrite the whole file on every keystroke. Call `flush()` before quitting.
    public func setNote(_ text: String, for day: DayKey) {
        mutateDataDeferred { d in
            if let i = d.notes.firstIndex(where: { $0.day == day }) {
                if text.isEmpty { d.notes.remove(at: i) } else {
                    d.notes[i].text = text
                    d.notes[i].updatedAt = self.currentDate
                }
            } else if !text.isEmpty {
                d.notes.append(DayNote(day: day, text: text, updatedAt: self.currentDate))
            }
        }
    }

    /// Days that have a note, newest first.
    public func noteDays() -> [DayKey] {
        data.notes.map(\.day).sorted(by: >)
    }

    /// Turns the caret's line into a task for `day` and removes it from the note.
    /// Returns nil (and changes nothing) if the line has no usable title.
    public func convertNoteLine(atUTF16Offset offset: Int, day: DayKey) -> (task: TaskItem, newText: String, newCaret: Int)? {
        let text = note(for: day)
        let line = NoteLines.lineRange(in: text, utf16Offset: offset)
        guard let title = NoteLines.taskTitle(fromLine: String(text[line])) else { return nil }
        var removal = line
        if line.upperBound < text.endIndex {
            removal = line.lowerBound..<text.index(after: line.upperBound)      // line + its newline
        } else if line.lowerBound > text.startIndex {
            removal = text.index(before: line.lowerBound)..<line.upperBound     // preceding newline + last line
        }
        var newText = text
        newText.removeSubrange(removal)
        let caret = NSRange(removal, in: text).location
        guard let task = addTask(title: title, day: day) else { return nil }
        setNote(newText, for: day)
        flush()
        return (task, newText, min(caret, (newText as NSString).length))
    }
}
