import Foundation

/// One occurrence of a calendar event, from EventKit or an ICS link.
public struct CalendarEvent: Hashable, Identifiable, Sendable {
    public enum Source: Hashable, Sendable { case eventKit, ics(URL) }
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var location: String?
    public var notes: String?
    public var url: URL?
    public var calendarTitle: String
    public var colorHex: String?
    public var source: Source

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool, location: String? = nil,
                notes: String? = nil, url: URL? = nil, calendarTitle: String, colorHex: String? = nil, source: Source) {
        self.id = id; self.title = title; self.start = start; self.end = end; self.isAllDay = isAllDay
        self.location = location; self.notes = notes; self.url = url; self.calendarTitle = calendarTitle
        self.colorHex = colorHex; self.source = source
    }

    /// Video-call link found in the event's URL, location or notes.
    public var joinURL: URL? { MeetingLinks.joinURL(in: [url?.absoluteString, location, notes]) }
}
