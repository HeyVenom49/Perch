import Foundation
import PerchCore

func ics(_ body: String) -> String {
    "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + body.replacingOccurrences(of: "\n", with: "\r\n") + "\r\nEND:VCALENDAR\r\n"
}

func utc(_ s: String) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "UTC")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: s)!
}

func local(_ s: String) -> Date { TestClockDate.local(s) }

enum TestClockDate {
    static func local(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }
}

let icsURL = URL(string: "https://example.com/cal.ics")!
let bigWindow = DateInterval(start: utc("2026-11-01 00:00"), end: utc("2027-03-01 00:00"))

func parse(_ body: String, window: DateInterval = bigWindow) -> [CalendarEvent] {
    ICSParser.parse(ics(body), calendarTitle: "Test", sourceURL: icsURL, window: window)
}

@MainActor func runCalendarChecks() {
    suite("ICS UTC event") {
        let e = parse("""
        BEGIN:VEVENT
        UID:a1
        SUMMARY:Standup
        DTSTART:20261204T150000Z
        DTEND:20261204T153000Z
        END:VEVENT
        """)
        expectEqual(e.count, 1)
        expectEqual(e.first?.title, "Standup")
        expectEqual(e.first?.start, utc("2026-12-04 15:00"))
        expectEqual(e.first?.end, utc("2026-12-04 15:30"))
        expect(e.first?.isAllDay == false, "timed")
    }
    suite("ICS TZID") {
        let e = parse("""
        BEGIN:VEVENT
        UID:a2
        SUMMARY:NY
        DTSTART;TZID=America/New_York:20261204T090000
        DTEND;TZID=America/New_York:20261204T100000
        END:VEVENT
        """)
        expectEqual(e.first?.start, utc("2026-12-04 14:00"))
    }
    suite("ICS all-day") {
        let e = parse("""
        BEGIN:VEVENT
        UID:a3
        SUMMARY:Holiday
        DTSTART;VALUE=DATE:20261205
        DTEND;VALUE=DATE:20261206
        END:VEVENT
        """)
        expect(e.first?.isAllDay == true, "all-day")
        expectEqual(e.first?.start, local("2026-12-05 00:00"))
        expectEqual(e.first?.end, local("2026-12-06 00:00"))
    }
    suite("ICS folding and escapes") {
        let e = parse("""
        BEGIN:VEVENT
        UID:a4
        SUMMARY:Plan\\, review
        DESCRIPTION:Line one\\nJoin: https://meet.google
         .com/abc-defg-hij
        DTSTART:20261204T150000Z
        DURATION:PT45M
        END:VEVENT
        """)
        expectEqual(e.first?.title, "Plan, review")
        expectEqual(e.first?.notes, "Line one\nJoin: https://meet.google.com/abc-defg-hij")
        expectEqual(e.first?.end, utc("2026-12-04 15:45"))
    }
    suite("ICS weekly BYDAY COUNT") {
        let e = parse("""
        BEGIN:VEVENT
        UID:w1
        SUMMARY:Gym
        DTSTART:20261130T070000Z
        DTEND:20261130T080000Z
        RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-11-30 07:00"), utc("2026-12-02 07:00"),
                                     utc("2026-12-07 07:00"), utc("2026-12-09 07:00")])
        expect(Set(e.map(\.id)).count == 4, "unique occurrence ids")
    }
    suite("ICS daily UNTIL with EXDATE") {
        let e = parse("""
        BEGIN:VEVENT
        UID:d1
        SUMMARY:Daily
        DTSTART:20261201T090000Z
        DTEND:20261201T091500Z
        RRULE:FREQ=DAILY;UNTIL=20261205T090000Z
        EXDATE:20261203T090000Z
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-12-01 09:00"), utc("2026-12-02 09:00"),
                                     utc("2026-12-04 09:00"), utc("2026-12-05 09:00")])
    }
    suite("ICS RECURRENCE-ID override and cancel") {
        let e = parse("""
        BEGIN:VEVENT
        UID:r1
        SUMMARY:Sync
        DTSTART:20261201T100000Z
        DTEND:20261201T103000Z
        RRULE:FREQ=DAILY;COUNT=3
        END:VEVENT
        BEGIN:VEVENT
        UID:r1
        RECURRENCE-ID:20261202T100000Z
        SUMMARY:Sync (moved)
        DTSTART:20261202T150000Z
        DTEND:20261202T153000Z
        END:VEVENT
        BEGIN:VEVENT
        UID:r1
        RECURRENCE-ID:20261203T100000Z
        STATUS:CANCELLED
        DTSTART:20261203T100000Z
        DTEND:20261203T103000Z
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-12-01 10:00"), utc("2026-12-02 15:00")])
        expectEqual(e.last?.title, "Sync (moved)")
    }
    suite("ICS unbounded daily terminates in window") {
        let w = DateInterval(start: utc("2026-12-04 00:00"), end: utc("2026-12-18 00:00"))
        let e = parse("""
        BEGIN:VEVENT
        UID:u1
        SUMMARY:Forever
        DTSTART:20200101T120000Z
        DTEND:20200101T121500Z
        RRULE:FREQ=DAILY
        END:VEVENT
        """, window: w)
        expectEqual(e.count, 14)
    }
    suite("ICS monthly interval") {
        let e = parse("""
        BEGIN:VEVENT
        UID:m1
        SUMMARY:Rent
        DTSTART:20261201T090000Z
        DTEND:20261201T091500Z
        RRULE:FREQ=MONTHLY;INTERVAL=1;COUNT=3
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-12-01 09:00"), utc("2027-01-01 09:00"), utc("2027-02-01 09:00")])
    }
    suite("ICS window excludes past") {
        let w = DateInterval(start: utc("2026-12-04 00:00"), end: utc("2026-12-18 00:00"))
        let e = parse("""
        BEGIN:VEVENT
        UID:p1
        SUMMARY:Old
        DTSTART:20261201T090000Z
        DTEND:20261201T100000Z
        END:VEVENT
        """, window: w)
        expect(e.isEmpty, "past event excluded")
    }
    suite("ICS garbage") {
        expect(ICSParser.parse("not a calendar", calendarTitle: "x", sourceURL: icsURL, window: bigWindow).isEmpty, "empty")
    }
    suite("MeetingLinks") {
        expectEqual(MeetingLinks.joinURL(in: [nil, "Dial https://acme.zoom.us/j/123456789?pwd=abc now"])?.absoluteString,
                    "https://acme.zoom.us/j/123456789?pwd=abc")
        expectEqual(MeetingLinks.joinURL(in: ["(https://meet.google.com/abc-defg-hij)."])?.absoluteString,
                    "https://meet.google.com/abc-defg-hij")
        expectEqual(MeetingLinks.joinURL(in: ["https://teams.microsoft.com/l/meetup-join/19%3ameeting_x/0?context=y"])?.host(),
                    "teams.microsoft.com")
        expectEqual(MeetingLinks.joinURL(in: ["<https://acme.webex.com/meet/jane>"])?.absoluteString,
                    "https://acme.webex.com/meet/jane")
        expect(MeetingLinks.joinURL(in: ["https://example.com/agenda", nil]) == nil, "no link")
        expectEqual(MeetingLinks.joinURL(in: ["https://meet.google.com/aaa-bbbb-ccc", "https://zoom.us/j/1"])?.host(),
                    "meet.google.com", "first text wins")
    }
}

func ev(_ id: String, _ start: String, _ end: String, allDay: Bool = false) -> CalendarEvent {
    CalendarEvent(id: id, title: id, start: local(start), end: local(end), isAllDay: allDay,
                  calendarTitle: "T", source: .eventKit)
}

@MainActor func runCalendarQueryChecks() {
    let now = local("2026-12-04 10:00")
    suite("upcoming grouping") {
        let events = [
            ev("late", "2026-12-04 23:30", "2026-12-05 00:30"),
            ev("tomorrow", "2026-12-05 09:00", "2026-12-05 10:00"),
            ev("ended", "2026-12-04 08:00", "2026-12-04 09:00"),
            ev("now", "2026-12-04 09:30", "2026-12-04 10:30"),
            ev("allday", "2026-12-04 00:00", "2026-12-05 00:00", allDay: true),
            ev("now", "2026-12-04 09:30", "2026-12-04 10:30"),
            ev("far", "2026-12-18 09:00", "2026-12-18 10:00"),
            ev("day14", "2026-12-17 09:00", "2026-12-17 10:00"),
        ]
        let g = CalendarQueries.upcoming(events, now: now)
        expectEqual(g.map(\.day.string), ["2026-12-04", "2026-12-05", "2026-12-17"])
        expectEqual(g[0].events.map(\.id), ["allday", "now", "late"])
        expectEqual(g[1].events.map(\.id), ["tomorrow"])
    }
    suite("next event") {
        let events = [ev("allday", "2026-12-04 00:00", "2026-12-05 00:00", allDay: true),
                      ev("b", "2026-12-04 14:00", "2026-12-04 15:00"),
                      ev("a", "2026-12-04 11:00", "2026-12-04 12:00"),
                      ev("ended", "2026-12-04 08:00", "2026-12-04 09:00")]
        expectEqual(CalendarQueries.next(events, now: now)?.id, "a")
        expect(CalendarQueries.next([], now: now) == nil, "none")
    }
}

@MainActor func runCalendarFixChecks() {
    suite("ICS override moved into window from outside") {
        let w = DateInterval(start: utc("2026-12-04 00:00"), end: utc("2026-12-18 00:00"))
        let e = parse("""
        BEGIN:VEVENT
        UID:o1
        SUMMARY:Review
        DTSTART:20261201T100000Z
        DTEND:20261201T110000Z
        RRULE:FREQ=DAILY;COUNT=3
        END:VEVENT
        BEGIN:VEVENT
        UID:o1
        RECURRENCE-ID:20261202T100000Z
        SUMMARY:Review (moved)
        DTSTART:20261205T100000Z
        DTEND:20261205T110000Z
        END:VEVENT
        """, window: w)
        expectEqual(e.map(\.title), ["Review (moved)"])
    }
    suite("ICS monthly nth weekday") {
        let e = parse("""
        BEGIN:VEVENT
        UID:n1
        SUMMARY:Board
        DTSTART:20261208T090000Z
        DTEND:20261208T100000Z
        RRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=3
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-12-08 09:00"), utc("2027-01-12 09:00"), utc("2027-02-09 09:00")])
    }
    suite("ICS monthly last friday") {
        let e = parse("""
        BEGIN:VEVENT
        UID:n2
        SUMMARY:Retro
        DTSTART:20261225T090000Z
        DTEND:20261225T100000Z
        RRULE:FREQ=MONTHLY;BYDAY=-1FR;COUNT=2
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-12-25 09:00"), utc("2027-01-29 09:00")])
    }
    suite("ICS monthly by month day") {
        let e = parse("""
        BEGIN:VEVENT
        UID:n3
        SUMMARY:Pay
        DTSTART:20261201T090000Z
        DTEND:20261201T091500Z
        RRULE:FREQ=MONTHLY;BYMONTHDAY=1,15;COUNT=3
        END:VEVENT
        """)
        expectEqual(e.map(\.start), [utc("2026-12-01 09:00"), utc("2026-12-15 09:00"), utc("2027-01-01 09:00")])
    }
    suite("ICS unsupported rule shows only first occurrence") {
        let e = parse("""
        BEGIN:VEVENT
        UID:x1
        SUMMARY:Odd
        DTSTART:20261201T090000Z
        DTEND:20261201T091500Z
        RRULE:FREQ=YEARLY;BYMONTH=1,6;BYSETPOS=-1;BYDAY=MO
        END:VEVENT
        BEGIN:VEVENT
        UID:x2
        SUMMARY:Hourly
        DTSTART:20261201T090000Z
        DTEND:20261201T091500Z
        RRULE:FREQ=HOURLY;COUNT=5
        END:VEVENT
        """)
        expectEqual(e.map(\.title), ["Hourly", "Odd"])
    }
    suite("ICS Windows time zone names") {
        let e = parse("""
        BEGIN:VEVENT
        UID:tz1
        SUMMARY:Outlook
        DTSTART;TZID=Pacific Standard Time:20261204T090000
        DTEND;TZID=Pacific Standard Time:20261204T100000
        END:VEVENT
        BEGIN:VEVENT
        UID:tz2
        SUMMARY:India
        DTSTART;TZID=India Standard Time:20261204T090000
        DTEND;TZID=India Standard Time:20261204T100000
        END:VEVENT
        """)
        expectEqual(e.first { $0.title == "Outlook" }?.start, utc("2026-12-04 17:00"))
        expectEqual(e.first { $0.title == "India" }?.start, utc("2026-12-04 03:30"))
    }
}
