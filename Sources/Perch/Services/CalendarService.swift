import AppKit
import EventKit
import PerchCore

/// Reads events from Apple Calendar (EventKit) and ICS links. Read-only.
@MainActor @Observable final class CalendarService {
    enum Access { case notDetermined, granted, denied }

    private(set) var events: [CalendarEvent] = []
    private(set) var access: Access = .notDetermined
    private(set) var lastICSError: [URL: String] = [:]
    /// Private calendar links contain secret tokens, so they're kept in the Keychain.
    var icsURLs: [URL] {
        didSet {
            Keychain.set(icsURLs.map(\.absoluteString).joined(separator: "\n"), for: "calendar.icsURLs")
            Task { await refresh() }
        }
    }

    static let windowDays = 14

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var ekEvents: [CalendarEvent] = []
    @ObservationIgnored private var icsEvents: [URL: [CalendarEvent]] = [:]
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var refreshAgain = false

    init() {
        // Move links saved by older versions out of UserDefaults into the Keychain.
        if let legacy = UserDefaults.standard.stringArray(forKey: "calendar.icsURLs") {
            Keychain.set(legacy.joined(separator: "\n"), for: "calendar.icsURLs")
            UserDefaults.standard.removeObject(forKey: "calendar.icsURLs")
        }
        icsURLs = (Keychain.get("calendar.icsURLs") ?? "").split(separator: "\n").compactMap { URL(string: String($0)) }
        updateAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadEventKit() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { Task { await self?.refresh() } }
        }
        let t = Timer(timeInterval: 15 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { Task { await self?.refresh() } }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Task { await refresh() }
    }

    private func updateAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .notDetermined
        default: access = .denied
        }
    }

    func requestAccess() async {
        _ = try? await store.requestFullAccessToEvents()
        updateAccess()
        await refresh()
    }

    /// One refresh at a time; a request during a refresh runs once more afterwards (newest wins).
    func refresh() async {
        if refreshing { refreshAgain = true; return }
        refreshing = true
        repeat {
            refreshAgain = false
            reloadEventKit()
            await reloadICS()
        } while refreshAgain
        refreshing = false
    }

    private var window: DateInterval {
        let start = Calendar.current.startOfDay(for: Date())
        return DateInterval(start: start, end: Calendar.current.date(byAdding: .day, value: Self.windowDays, to: start)!)
    }

    private func reloadEventKit() {
        updateAccess()
        guard access == .granted else { ekEvents = []; merge(); return }
        let w = window
        let predicate = store.predicateForEvents(withStart: w.start, end: w.end, calendars: nil)
        ekEvents = store.events(matching: predicate).compactMap { e in
            guard e.status != .canceled else { return nil }
            // The external identifier survives full re-syncs (the local one can change and re-fire alerts).
            let stable = e.calendarItemExternalIdentifier ?? e.calendarItemIdentifier
            let occurrenceID = "\(stable)@\(Int(e.startDate.timeIntervalSince1970))"
            return CalendarEvent(id: occurrenceID, title: e.title ?? "Untitled", start: e.startDate, end: e.endDate,
                                 isAllDay: e.isAllDay, location: e.location, notes: e.notes, url: e.url,
                                 calendarTitle: e.calendar.title, colorHex: e.calendar.color.hexString,
                                 source: .eventKit)
        }
        merge()
    }

    private func reloadICS() async {
        let w = window
        for url in icsURLs {
            var fetchURL = url
            if ["webcal", "http"].contains(url.scheme?.lowercased() ?? ""),
               var c = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                c.scheme = "https"   // macOS blocks plain http
                fetchURL = c.url ?? url
            }
            do {
                let (data, response) = try await URLSession.shared.data(from: fetchURL)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                let fallback = url.host() ?? "Calendar"
                // Parsing a large feed is CPU work; keep it off the main thread.
                let parsed = await Task.detached(priority: .utility) {
                    let text = String(decoding: data, as: UTF8.self)
                    return ICSParser.parse(text, calendarTitle: CalendarService.calendarName(in: text) ?? fallback,
                                           sourceURL: url, window: w)
                }.value
                icsEvents[url] = parsed
                lastICSError[url] = nil
            } catch {
                lastICSError[url] = error.localizedDescription   // keep the last good copy
            }
        }
        icsEvents = icsEvents.filter { icsURLs.contains($0.key) }
        lastICSError = lastICSError.filter { icsURLs.contains($0.key) }
        merge()
    }

    private func merge() {
        events = (ekEvents + icsEvents.values.flatMap { $0 }).sorted { $0.start < $1.start }
    }

    nonisolated static func calendarName(in ics: String) -> String? {
        for line in ics.split(whereSeparator: \.isNewline) where line.hasPrefix("X-WR-CALNAME:") {
            let name = line.dropFirst("X-WR-CALNAME:".count).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }
        return nil
    }
}

extension NSColor {
    var hexString: String? {
        guard let c = usingColorSpace(.sRGB) else { return nil }
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}
