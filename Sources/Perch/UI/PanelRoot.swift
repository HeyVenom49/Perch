import SwiftUI
import AppKit
import PerchCore
import PerchUI

/// The open panel: builds each place's model from the live services and wires the actions.
struct PanelRoot: View {
    @Environment(NotchController.self) private var controller
    @Environment(PlannerStore.self) private var store
    @Environment(FocusEngine.self) private var focus
    @Environment(CalendarService.self) private var calendar
    @Environment(AlertCenter.self) private var alerts
    @Environment(ClipWatcher.self) private var clips
    @Environment(MusicController.self) private var music
    @Environment(AudioOutputs.self) private var outputs
    @Environment(AppVolumes.self) private var appVolumes
    @Environment(AppAudioList.self) private var appAudio
    @Environment(LookStore.self) private var look
    @Environment(DayPrompts.self) private var prompts
    @Environment(ShelfService.self) private var shelf
    @AppStorage("tasks.mode") private var mode = "day"
    @Environment(RemindersSync.self) private var reminders
    @ViewState private var notesDay: DayKey?
    @ViewState private var homeBodyHeight: CGFloat = 0
    @ViewState private var stripsHeight: CGFloat = 0
    @ViewState private var welcomeChoices: [String: Bool] = [:]
    @ViewState private var toast: String?

    var body: some View {
        if controller.showingWelcome { welcome } else { panel }
    }

    // MARK: Welcome

    private var welcome: some View {
        let features = [
            WelcomeFeature(id: "calendar", title: "Calendar and meeting alerts", reason: "See what's next and join calls from the notch", symbol: "calendar", isOn: welcomeChoices["calendar"] ?? true),
            WelcomeFeature(id: "music", title: "Music and Spotify controls", reason: "Play, pause and skip, with album artwork", symbol: "music.note", isOn: welcomeChoices["music"] ?? true),
            WelcomeFeature(id: "clips", title: "Clips", reason: "Keep your recent copies and screenshots", symbol: "doc.on.clipboard", isOn: welcomeChoices["clips"] ?? false),
            WelcomeFeature(id: "reminders", title: "Sync with Reminders", reason: "Your tasks on iPhone and Apple Watch", symbol: "checklist", isOn: welcomeChoices["reminders"] ?? false),
        ]
        var a = WelcomeActions()
        a.toggle = { id in welcomeChoices[id] = !(welcomeChoices[id] ?? false) }
        a.back = { withAnimation(.easeOut(duration: 0.18)) { controller.welcome.back() } }
        a.next = {
            if controller.welcome.step == 2 { applyWelcomeChoices() }
            withAnimation(.easeOut(duration: 0.18)) { controller.welcome.next() }
        }
        a.finish = { controller.finishWelcome() }
        return PanelFrame(place: .home, date: Format.homeDate(Date()), height: Place.today.height, notchGap: controller.notchWidth + 8,
                          drawsBackground: false, showsNavigation: false) {
            WelcomeView(step: controller.welcome.step, features: features, actions: a)
        }
        .onAppear(perform: seedWelcomeChoices)
        .environment(\.perchTextScale, AppSettings.shared.panel.textScale)
    }

    /// The switches start from what's set now, so replaying the welcome never turns anything off by surprise.
    private func seedWelcomeChoices() {
        // Reopened mid-way (a permission prompt took focus): keep the person's place and switches.
        guard controller.welcome.seedsChoices else { return }
        welcomeChoices = ["calendar": calendar.access != .denied, "music": music.controlsEnabled,
                          "clips": clips.enabled, "reminders": reminders.enabled]
    }

    /// Applies only the switches that changed; permissions are asked now, only for what was turned on.
    private func applyWelcomeChoices() {
        if let on = welcomeChoices["music"], on != music.controlsEnabled { music.controlsEnabled = on }
        // Ask macOS now, at a moment the person understands, even if the switch was already on.
        if welcomeChoices["music"] == true { music.askForPermissions() }
        if let on = welcomeChoices["clips"], on != clips.enabled { clips.enabled = on }
        let wantsCalendar = welcomeChoices["calendar"] == true && calendar.access == .notDetermined
        let wantsReminders = welcomeChoices["reminders"].map { $0 != reminders.enabled } ?? false
        Task {
            if wantsCalendar { await calendar.requestAccess() }
            if wantsReminders { reminders.enabled = welcomeChoices["reminders"] ?? false }
        }
    }

    // MARK: Panel

    @ViewBuilder private var panel: some View {
        let place = controller.place
        // Times on screen (song position, "In 5 min", alert countdown) need a clock.
        let tick: TimeInterval = (place == .home || place == .playing || place == .focus) ? 1 : (place == .upNext ? 30 : 60)
        TimelineView(.periodic(from: .now, by: tick)) { ctx in
            PanelFrame(place: place, date: Format.homeDate(ctx.date),
                       height: place == .home ? nil : Place.today.height, notchGap: controller.notchWidth + 8,
                       drawsBackground: false,
                       open: { controller.navigate(to: $0) }, settings: { controller.openSettings() }) {
                let alert = alertModel(now: ctx.date)
                let hasStrips = store.lastError != nil || alert != nil
                VStack(alignment: .leading, spacing: 12) {
                    if hasStrips {
                        VStack(alignment: .leading, spacing: 12) {
                            if let error = store.lastError { NoticeStrip(text: error, dismiss: store.dismissError) }
                            // Alerts show above whatever you're looking at; they never pull you away from typing.
                            if let alert { AlertStrip(alert: alert, actions: homeActions) }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stripsHeight = $0 }
                    }
                    // Pages overlap while one fades into the next (never stacked).
                    ZStack(alignment: .topLeading) {
                        screen(place, now: ctx.date)
                            .id(place)
                            .transition(Feel.crossFade)
                    }
                }
                // Home hugs its content: Home's own height plus any strips (a page fading out never counts).
                .onChange(of: homeBodyHeight + (hasStrips ? stripsHeight + 12 : 0), initial: true) { _, h in
                    if homeBodyHeight > 0 { controller.setHomeHeight(h + 66) }
                }
            }
        }
        .environment(\.perchTextScale, AppSettings.shared.panel.textScale)
        .background(shortcuts)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).ptype(.button).foregroundStyle(.black)
                    .padding(.horizontal, 12).frame(height: 26).background(.white, in: .capsule)
                    .padding(.bottom, 10).transition(.opacity)
            }
        }
        .onAppear { prompts.panelOpened() }   // daily Plan / Wrap up check on every open
    }

    @ViewBuilder private func screen(_ place: Place, now: Date) -> some View {
        switch place {
        case .home:
            HomeView(model: homeModel(now: now), actions: homeActions)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { homeBodyHeight = $0 }
        case .today: todayScreen
        case .upNext: UpNextView(model: upNextModel(now: now), actions: upNextActions)
        case .playing: playingScreen(now: now)
        case .focus: focusScreen(now: now)
        case .notes: notesScreen
        case .clips: clipsScreen
        case .shelf: shelfScreen
        case .insights: InsightsView(model: insightsModel)
        }
    }

    private func toggleDone(_ id: UUID) {
        let done = !(store.data.tasks.first { $0.id == id }?.isDone ?? false)
        if done { Feel.tap() }
        withAnimation(.easeOut(duration: 0.2)) { store.setDone(id, done) }
    }

    // MARK: Keyboard: ⌘1…⌘8

    private var shortcuts: some View {
        ZStack {
            ForEach(Place.allCases, id: \.self) { p in
                Button("") { controller.navigate(to: p) }
                    .keyboardShortcut(KeyEquivalent(Character("\(p.shortcut)")), modifiers: .command)
            }
        }
        .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }

    private func flash(_ s: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { withAnimation(.easeIn(duration: 0.2)) { if toast == s { toast = nil } } }
    }

    // MARK: Shared pieces

    private func nowPlayingModel(now: Date) -> NowPlayingModel? {
        guard let np = music.nowPlaying else { return nil }
        let pos = np.position(at: now)
        let progress = (pos != nil && (np.duration ?? 0) > 0) ? pos! / np.duration! : nil
        return NowPlayingModel(title: np.title, artist: np.artist, album: np.album, source: np.app.displayName,
                               isPlaying: np.isPlaying, progress: progress,
                               elapsed: pos.map(Format.duration),
                               remaining: (pos != nil && np.duration != nil) ? "-" + Format.duration(np.duration! - pos!) : nil)
    }

    private var focusModel: FocusModel {
        let isStopwatch = focus.timer?.mode == .stopwatch
        let display = focus.isActive ? (focus.isFinished ? "Done" : FocusEngine.format(focus.displaySeconds))
                                     : (focus.stopwatchMode ? "00:00" : FocusEngine.format(TimeInterval(focus.selectedMinutes * 60)))
        let ends: String? = (focus.isRunning && !isStopwatch)
            ? Date().addingTimeInterval(focus.displaySeconds).formatted(date: .omitted, time: .shortened) : nil
        return FocusModel(display: display, isActive: focus.isActive, isRunning: focus.isRunning, isPaused: focus.isPaused,
                          isFinished: focus.isFinished, isStopwatch: isStopwatch,
                          lastMinute: focus.isRunning && !isStopwatch && focus.displaySeconds < 60,
                          idleLabel: focus.stopwatchMode ? "stopwatch" : "\(focus.selectedMinutes) min",
                          seconds: focus.displaySeconds, ends: ends)
    }

    // MARK: Home

    private func homeModel(now: Date) -> HomeModel {
        let (rows, more) = TaskRowModel.todayPreview(store.data.tasks, today: store.today)
        let hint: String? = switch prompts.active {
        case .plan: "Plan my day"
        case .wrapUp: "Wrap up"
        case nil: nil
        }
        var m = HomeModel(date: Format.homeDate(now), nowPlaying: nowPlayingModel(now: now), artwork: music.artwork, focus: focusModel,
                          upNext: upNextState(now: now), today: rows, moreToday: more, alert: nil, dayHint: hint,
                          upNextThen: upNextThen(now: now))
        (m.todayDone, m.todayTotal) = TaskRowModel.todayProgress(store.data.tasks, today: store.today)
        m.musicNeedsPermission = musicNeedsPermission
        m.shelf = HomePeek(count: shelf.items.count, images: shelf.items.prefix(3).compactMap { shelf.icon(for: $0) })
        let clipItems = clips.enabled ? clips.history.items : []
        m.clips = HomePeek(count: clipItems.count, images: clipItems.compactMap { clips.thumbnails[$0.id] })
        return m
    }

    private func upNextState(now: Date) -> UpNextState {
        if calendar.events.isEmpty && calendar.icsURLs.isEmpty {
            switch calendar.access {
            case .notDetermined: return .access(.notDetermined)
            case .denied: return .access(.denied)
            case .granted: break
            }
        }
        if let next = CalendarQueries.next(calendar.events, now: now), DayKey(next.start) == store.today {
            return .event(EventModel(event: next, now: now))
        }
        let tomorrow = store.today.adding(days: 1)
        let first = calendar.events.filter { !$0.isAllDay && DayKey($0.start) == tomorrow }.min { $0.start < $1.start }
        return .noneToday(tomorrow: first.map { "Tomorrow \(Format.timeRange($0.start, $0.end).prefix(5)), \($0.title)" })
    }

    /// The meeting after the next one, today only: "Then 16:00, Standup".
    private func upNextThen(now: Date) -> String? {
        guard let next = CalendarQueries.next(calendar.events, now: now), DayKey(next.start) == store.today else { return nil }
        let then = calendar.events
            .filter { !$0.isAllDay && $0.start > next.start && DayKey($0.start) == store.today }
            .min { $0.start < $1.start }
        return then.map { "Then \(Format.timeRange($0.start, $0.end).prefix(5)), \($0.title)" }
    }

    private func alertModel(now: Date) -> AlertModel? {
        guard let a = alerts.current else { return nil }
        let time = a.subjectTime.formatted(date: .omitted, time: .shortened)
        let mins = Int((a.subjectTime.timeIntervalSince(now) / 60).rounded(.up))
        let isMeeting: Bool, hasJoin: Bool
        switch a.kind {
        case .meeting(_, let url): isMeeting = true; hasJoin = url != nil
        case .task: isMeeting = false; hasJoin = false
        }
        let subtitle = mins > 0 ? "In \(mins) min, \(time)" : (mins == 0 ? "Now, \(time)" : (isMeeting ? "Started \(-mins) min ago" : "Due \(time)"))
        return AlertModel(title: a.title, subtitle: subtitle, isMeeting: isMeeting, hasJoin: hasJoin)
    }

    private var homeActions: HomeActions {
        var a = HomeActions()
        a.open = { controller.navigate(to: $0) }
        a.openMusicSettings = { controller.openSettingsPane(.music) }
        a.playPause = music.playPause
        a.next = music.next
        a.previous = music.previous
        a.openMusic = { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Music.app")) }
        a.join = { NSWorkspace.shared.open($0) }
        a.toggleTask = { id in toggleDone(id) }
        a.addTask = { controller.navigate(to: .today) }
        a.pauseFocus = focus.pause
        a.resumeFocus = focus.resume
        a.stopFocus = focus.stop
        a.startFocus = { focus.start(focus.stopwatchMode ? .stopwatch() : .countdown(minutes: focus.selectedMinutes)) }
        a.alertPrimary = {
            if case .task = alerts.current?.kind { alerts.markDone() } else { alerts.join() }
        }
        a.alertSnooze = { alerts.snooze(minutes: { if case .task = alerts.current?.kind { return 10 }; return 5 }()) }
        a.alertDismiss = alerts.dismiss
        a.requestCalendar = { Task { await calendar.requestAccess() } }
        a.openPrivacy = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }
        return a
    }

    // MARK: Today

    private var todayScreen: some View {
        let today = store.today
        let todayTasks = store.todayTasks()
        let isWeek = mode == "week"
        let week = TaskQueries.week(store.data.tasks, from: today).map {
            WeekDayModel(day: $0.day, heading: Format.dayHeading($0.day, today: today), tasks: $0.tasks.map { TaskRowModel(task: $0, today: today) })
        }
        let open = isWeek ? week.flatMap(\.tasks).filter { !$0.done }.count : todayTasks.filter { !$0.isDone }.count
        let model = TodayModel(isWeek: isWeek, today: todayTasks.map { TaskRowModel(task: $0, today: today) },
                               inbox: store.inboxTasks().map { TaskRowModel(task: $0, today: today) },
                               week: week, openCount: open, card: dayCard)
        var actions = TodayActions()
        actions.setWeek = { mode = $0 ? "week" : "day" }
        actions.toggle = { id in toggleDone(id) }
        actions.plan = { prompts.show(.plan) }
        actions.wrapUp = { prompts.show(.wrapUp) }
        actions.cardDismiss = prompts.dismiss
        actions.cardPrimary = {
            switch prompts.active {
            case .plan:
                for p in DayPlanner.plan(tasks: store.data.tasks, events: calendar.events, now: store.currentDate) {
                    store.updateTask(p.id) { $0.time = p.time; if $0.day == nil || $0.day! < today { $0.day = today } }
                }
            case .wrapUp:
                for t in DayPlanner.wrapUp(tasks: store.data.tasks, today: today).leftover {
                    store.updateTask(t.id) { $0.day = today.adding(days: 1); $0.time = nil }
                }
            case nil: break
            }
            prompts.dismiss()
        }
        actions.cardSecondary = {
            for t in DayPlanner.wrapUp(tasks: store.data.tasks, today: today).leftover {
                store.updateTask(t.id) { $0.day = nil; $0.time = nil }
            }
            prompts.dismiss()
        }
        return TodayView(model: model, actions: actions,
                         addField: { inbox in AnyView(AddTaskField(columnDay: inbox ? nil : today, inbox: inbox)) },
                         row: { m in
                             if let t = store.data.tasks.first(where: { $0.id == m.id }) { return AnyView(TaskRowView(task: t, today: today)) }
                             return AnyView(TaskLine(m))
                         },
                         today: today,
                         dropTask: { id, day in
                             store.updateTask(id) { t in
                                 // A carried-over task dropped on Today keeps its earlier day (it's already in Today).
                                 if day == today, let d = t.day, d <= today { return }
                                 t.day = day
                                 if day == nil { t.time = nil }
                             }
                             store.move(id, before: nil)   // dropped on a column: goes to the end
                             return true
                         })
    }

    private var dayCard: DayCardModel? {
        switch prompts.active {
        case .plan:
            let plan = DayPlanner.plan(tasks: store.data.tasks, events: calendar.events, now: store.currentDate)
            let lines = plan.map { p in
                String(format: "%02d:%02d   ", p.time.hour, p.time.minute) + (store.data.tasks.first { $0.id == p.id }?.title ?? "")
            }
            let anyUntimed = store.todayTasks().contains { !$0.isDone && $0.time == nil }
            return DayCardModel(kind: .plan, lines: lines,
                                message: lines.isEmpty ? (anyUntimed ? "No free half-hour left before 18:00 today." : "Every task already has a time.")
                                                       : "Each gets 30 minutes and a reminder.")
        case .wrapUp:
            let w = DayPlanner.wrapUp(tasks: store.data.tasks, today: store.today)
            var msg = w.completed.isEmpty ? "Nothing ticked off today." : "You finished \(w.completed.count) task\(w.completed.count == 1 ? "" : "s") today."
            if !w.leftover.isEmpty { msg += " Still open: " + w.leftover.prefix(3).map(\.title).joined(separator: ", ") + (w.leftover.count > 3 ? " and \(w.leftover.count - 3) more." : ".") }
            return DayCardModel(kind: .wrapUp, lines: [], message: msg)
        case nil:
            return nil
        }
    }

    // MARK: Up next

    private func upNextModel(now: Date) -> UpNextModel {
        let days = CalendarQueries.upcoming(calendar.events, now: now, days: CalendarService.windowDays).map {
            (heading: Format.dayHeading($0.day, today: store.today), events: $0.events.map { EventModel(event: $0, now: now) })
        }
        let access: CalendarAccessState = switch calendar.access {
        case .granted: .granted
        case .notDetermined: .notDetermined
        case .denied: .denied
        }
        return UpNextModel(days: days, access: access)   // the access prompt shows alongside events from calendar links
    }

    private var upNextActions: UpNextActions {
        var a = UpNextActions()
        a.join = { NSWorkspace.shared.open($0) }
        a.requestAccess = { Task { await calendar.requestAccess() } }
        a.openPrivacy = homeActions.openPrivacy
        return a
    }

    // MARK: Playing

    private func playingScreen(now: Date) -> some View {
        let (model, a) = playingParts(now: now)
        return LivePlayingView(model: model, actions: a)
    }

    private func focusScreen(now: Date) -> some View {
        @Bindable var focus = focus
        let (model, a) = playingParts(now: now)
        return FocusView(model: model, actions: a, volume: AnyView(
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(Ink.tertiary)
                Slider(value: $focus.volume, in: 0...1).controlSize(.mini).tint(.white)
            }))
    }

    /// The shown player is Music or Spotify, controls are on, and macOS has refused Perch.
    private var musicNeedsPermission: Bool {
        guard music.controlsEnabled, let app = music.nowPlaying?.app, app == .music || app == .spotify else { return false }
        return music.permission[app] == .denied
    }

    /// An app's icon by bundle ID (cached by AppKit).
    private static func appIcon(_ bundleID: String) -> NSImage? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.icon
    }

    private func playingParts(now: Date) -> (PlayingModel, PlayingActions) {
        let focus = focus
        var model = PlayingModel(nowPlaying: nowPlayingModel(now: now), artwork: music.artwork, focus: focusModel,
                                 selectedMinutes: focus.selectedMinutes, stopwatch: focus.stopwatchMode,
                                 sound: focus.sound?.label, sounds: NoiseGenerator.Sound.allCases.map(\.label))
        model.needsPermission = musicNeedsPermission
        var a = PlayingActions()
        a.playPause = music.playPause; a.next = music.next; a.previous = music.previous
        a.openMusic = homeActions.openMusic
        a.openMusicSettings = { controller.openSettingsPane(.music) }
        a.startFocus = { focus.start(focus.stopwatchMode ? .stopwatch() : .countdown(minutes: focus.selectedMinutes)) }
        a.pauseFocus = focus.pause; a.resumeFocus = focus.resume; a.addMinutes = focus.addMinutes; a.stopFocus = focus.stop
        a.pickMinutes = { focus.selectedMinutes = $0; focus.stopwatchMode = false }
        a.pickStopwatch = { focus.stopwatchMode = true }
        a.pickSound = { label in focus.sound = label.flatMap { NoiseGenerator.Sound(rawValue: $0.lowercased()) } }
        var m = model
        let c = music.controls, f = music.features
        m.controls = MusicControlsModel(shuffle: f.shuffle ? c.shuffle : nil, repeatMode: f.repeatModes.isEmpty ? nil : c.repeatMode?.rawValue,
                                        favorite: f.favorite ? c.favorite : nil, volume: outputs.volume)
        m.outputs = outputs.devices.map { OutputModel(id: $0.id, name: $0.name, symbol: $0.symbol, isCurrent: $0.id == outputs.current) }
        a.toggleShuffle = music.toggleShuffle
        a.cycleRepeat = music.cycleRepeat
        a.toggleFavorite = music.toggleFavorite
        a.setVolume = outputs.setVolume   // the Mac's volume, same as the volume keys
        let levels = appVolumes.levels, failed = appVolumes.failed
        m.apps = appAudio.apps.map { app in
            AppVolumeModel(id: app.id, name: app.name, icon: Self.appIcon(app.id), level: levels.level(app.id),
                           muted: levels.muted.contains(app.id), unavailable: failed.contains(app.id))
        }
        m.systemVolume = outputs.volume
        a.setAppVolume = { id, level in appVolumes.setLevel(level, for: id) }
        a.toggleAppMute = appVolumes.toggleMute
        a.pickOutput = outputs.select
        a.refreshControls = { music.refreshControls(); outputs.refresh() }
        return (m, a)
    }

    // MARK: Notes

    private var notesScreen: some View {
        let today = store.today
        let day = notesDay ?? today
        var days = store.noteDays()
        if !days.contains(today) { days.insert(today, at: 0) }
        let items = days.sorted(by: >).map { d -> (id: String, label: String, preview: String) in
            (d.string, d == today ? "Today" : d == today.adding(days: -1) ? "Yesterday" : Format.dayHeading(d, today: today),
             Format.notePreview(store.note(for: d)))
        }
        let editable = controller.hasKeyboard || controller.hadKeyboardThisOpen
        let note = store.note(for: day)
        let editor: AnyView = editable
            ? AnyView(ZStack(alignment: .topLeading) {
                NoteTextView(text: Binding(get: { store.note(for: day) }, set: { store.setNote($0, for: day) }),
                                   fontSize: 13 * AppSettings.shared.panel.textScale, focusToken: controller.openCount,
                                   onCommandReturn: { caret in
                                       guard let r = store.convertNoteLine(atUTF16Offset: caret, day: day) else { return nil }
                                       flash(day == today ? "Added to Today" : "Added to \(Format.dayHeading(day, today: today))")
                                       return (r.newText, r.newCaret)
                                   }).id(day)
                if note.isEmpty {
                    Text("Write anything. ⌘↩ turns a line into a task.").ptype(.body).foregroundStyle(Ink.tertiary)
                        .padding(.leading, 9).padding(.top, 6).allowsHitTesting(false)
                }
            })
            : AnyView(NoteText(store.note(for: day)).contentShape(.rect).onTapGesture { controller.panel.makeKey() })
        return NotesView(model: NotesModel(days: items, selected: day.string, words: Format.wordCount(note)),
                         select: { id in let d = DayKey(string: id); notesDay = (d == today) ? nil : d },
                         editor: editor)
    }

    // MARK: Clips

    private var clipsScreen: some View {
        let items = clips.history.items
        let models = items.map { c -> ClipModel in
            let kind: ClipModel.Kind = switch c.content {
            case .text(let s): .text(s)
            case .link(let u): .link(host: u.host() ?? u.absoluteString, path: u.path)
            case .image: .image
            case .file(let u): c.isScreenshot ? .screenshot : .file(name: u.lastPathComponent)
            }
            return ClipModel(id: c.id, kind: kind, preview: clips.thumbnails[c.id],
                             age: c.capturedAt.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))
        }
        return ClipsView(clips: models, enabled: clips.enabled, clear: clips.clear, turnOn: { clips.enabled = true },
                         wrap: { id, content in
                             guard let clip = items.first(where: { $0.id == id }) else { return content }
                             return AnyView(ClipItem(clip: clip, content: content, flash: flash))
                         })
    }

    // MARK: Shelf

    private static func fileDetail(_ url: URL) -> String? {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey])
        let folder = v?.isDirectory == true && v?.isPackage != true
        return Format.fileDetail(bytes: v?.fileSize.map(Int64.init), isFolder: folder)
    }

    private var shelfScreen: some View {
        let items = shelf.items
        let online = items.filter { !$0.isOnMissingVolume }
        let models = items.map { i in
            ShelfItemModel(id: i.id, name: i.name, icon: shelf.icon(for: i), offline: i.isOnMissingVolume,
                           detail: i.isOnMissingVolume ? nil : Self.fileDetail(shelf.url(of: i)))
        }
        return ShelfView(items: models, message: shelf.message, airDrop: { shelf.airDrop(online) }, clear: shelf.clear,
                         dragAll: AnyView(DragOutView(urls: online.map(shelf.url(of:)),
                                                      onDragged: { op in shelf.dragEnded(online, operation: op) }) {
                             PillButton("Drag all", symbol: "square.stack.3d.up")
                         }.fixedSize()),
                         wrap: { id, content in
                             guard let item = items.first(where: { $0.id == id }) else { return content }
                             return AnyView(DragOutView(urls: item.isOnMissingVolume ? [] : [shelf.url(of: item)],
                                                        onDragged: { op in shelf.dragEnded([item], operation: op) },
                                                        onDoubleClick: { shelf.open(item) },
                                                        menu: {
                                                            let m = NSMenu()
                                                            m.addItem(ClosureMenuItem("Open") { shelf.open(item) })
                                                            m.addItem(ClosureMenuItem("Show in Finder") { shelf.reveal(item) })
                                                            m.addItem(ClosureMenuItem("AirDrop…") { shelf.airDrop([item]) })
                                                            m.addItem(.separator())
                                                            m.addItem(ClosureMenuItem("Remove from Shelf") { shelf.remove([item.id]) })
                                                            return m
                                                        }) { content }
                                .frame(width: 96, height: 100))
                         })
    }

    // MARK: Insights

    private var insightsModel: InsightsModel {
        let s = Insights.summary(tasks: store.data.tasks, sessions: store.data.focusSessions, now: store.currentDate)
        let m = s.focusThisWeekMinutes
        let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "EEEEE"
        return InsightsModel(doneToday: s.completedToday, doneWeek: s.completedThisWeek,
                             focusWeek: Format.focusTime(minutes: m), streak: s.streakDays,
                             bars: s.dailyCompleted.map { (f.string(from: $0.day.startDate()), $0.count, $0.day == store.today) },
                             bestHours: s.bestHours.map { "between \($0.lowerBound):00 and \($0.upperBound + 1):00" },
                             focusBars: s.dailyFocusMinutes.map { (f.string(from: $0.day.startDate()), $0.count, $0.day == store.today) })
    }
}

/// Song position slider, updated once a second.
private struct Scrubber: View {
    @Environment(MusicController.self) private var music
    @ViewState private var dragging: Double?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let np = music.nowPlaying, let d = np.duration, d > 0 {
                Slider(value: Binding(get: { dragging ?? np.position(at: ctx.date) ?? 0 }, set: { dragging = $0 }), in: 0...d) { editing in
                    if !editing, let s = dragging { music.seek(to: s); dragging = nil }
                }
                .controlSize(.mini)   // tinted by the Music page with the cover's colour
            }
        }
    }
}

/// Music with its visualiser band. Its own view, so 30 Hz level updates redraw only this screen.
private struct LivePlayingView: View {
    let model: PlayingModel
    let actions: PlayingActions
    @Environment(AudioLevels.self) private var audio
    @Environment(LookStore.self) private var look
    @Environment(MusicController.self) private var music
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PlayingView(model: model, actions: actions, scrubber: AnyView(Scrubber()), levels: audio.levels,
                    palette: CoverGlowView.palette(music: music, look: look), reduceMotion: reduceMotion)
    }
}
