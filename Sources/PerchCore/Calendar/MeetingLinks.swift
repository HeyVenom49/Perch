import Foundation

public enum MeetingLinks {
    private static let patterns: [NSRegularExpression] = [
        #"https?://[\w.-]*zoom\.us/(?:j|my|w|s)/[^\s<>"']+"#,
        #"zoommtg://[^\s<>"']+"#,
        #"https://meet\.google\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}"#,
        #"https://teams\.microsoft\.com/l/meetup-join/[^\s<>"']+"#,
        #"https://teams\.live\.com/meet/[^\s<>"']+"#,
        #"https://[\w.-]+\.webex\.com/[^\s<>"']+"#,
    ].map { try! NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    private static let trailing = CharacterSet(charactersIn: ">).,;]")

    /// The first video-call link in the first text that has one.
    public static func joinURL(in texts: [String?]) -> URL? {
        for case let text? in texts {
            let ns = text as NSString
            var best: NSRange?
            for p in patterns {
                if let m = p.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                   best == nil || m.range.location < best!.location {
                    best = m.range
                }
            }
            if let best {
                var s = ns.substring(with: best)
                while let last = s.unicodeScalars.last, trailing.contains(last) { s.removeLast() }
                if let url = URL(string: s) { return url }
            }
        }
        return nil
    }
}
