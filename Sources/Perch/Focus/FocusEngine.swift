import AppKit
import PerchCore

/// Runs the focus timer: ticking, ears, ambient sound, chime, sleep handling, session logging.
@MainActor @Observable final class FocusEngine {
    private(set) var timer: FocusTimer?
    private(set) var now = Date()
    var sound: NoiseGenerator.Sound? {
        didSet {
            UserDefaults.standard.set(sound?.rawValue ?? "off", forKey: "focus.sound")
            syncSound()
        }
    }
    var volume: Float {
        didSet { UserDefaults.standard.set(volume, forKey: "focus.volume"); player.setVolume(volume) }
    }

    @ObservationIgnored private let store: PlannerStore
    @ObservationIgnored private let controller: NotchController
    @ObservationIgnored private let player = NoisePlayer()
    @ObservationIgnored private var ticker: Timer?

    static let presets = [15, 25, 45, 60]
    /// The length chosen in Playing (remembered).
    var selectedMinutes = UserDefaults.standard.object(forKey: "focus.minutes") as? Int ?? 25 {
        didSet { UserDefaults.standard.set(selectedMinutes, forKey: "focus.minutes") }
    }
    var stopwatchMode = UserDefaults.standard.bool(forKey: "focus.stopwatch") {
        didSet { UserDefaults.standard.set(stopwatchMode, forKey: "focus.stopwatch") }
    }

    init(store: PlannerStore, controller: NotchController) {
        self.store = store
        self.controller = controller
        let d = UserDefaults.standard
        sound = d.string(forKey: "focus.sound").flatMap(NoiseGenerator.Sound.init(rawValue:))
        volume = d.object(forKey: "focus.volume") as? Float ?? 0.5
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }   // time asleep never counts; owner resumes
        }
    }

    var isActive: Bool { timer != nil }
    var isRunning: Bool { timer?.isRunning ?? false }
    var isFinished: Bool { timer?.phase == .finished }
    var isPaused: Bool { timer?.phase == .paused }

    /// The big number: remaining for countdowns, elapsed for stopwatches.
    var displaySeconds: TimeInterval {
        guard let timer else { return 0 }
        return timer.remaining(at: now) ?? timer.elapsed(at: now)
    }

    func start(_ t: FocusTimer) {
        if timer != nil { stop() }
        var t = t
        now = Date()
        t.start(at: now)
        timer = t
        startTicking()
        syncSound()
        updateEars()
    }

    func pause() {
        guard timer?.isRunning == true else { return }
        now = Date()
        timer?.pause(at: now)
        syncSound()
        updateEars()
    }

    func resume() {
        guard timer?.phase == .paused else { return }
        now = Date()
        timer?.resume(at: now)
        startTicking()
        syncSound()
        updateEars()
    }

    func addMinutes(_ minutes: Int) {
        timer?.addMinutes(minutes)
        updateEars()
    }

    func stop() {
        now = Date()
        if var t = timer, let session = t.stop(at: now), session.activeSeconds >= 60 {
            store.logFocus(session)   // sessions under a minute aren't worth recording
        }
        timer = nil
        ticker?.invalidate(); ticker = nil
        player.stop()
        controller.focusEars = .none
    }

    private func startTicking() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        now = Date()
        guard var t = timer else { return }
        if t.checkFinished(at: now) {
            timer = t
            finish()
            return
        }
        if !t.isRunning { ticker?.invalidate(); ticker = nil }
        updateEars()
    }

    private func finish() {
        ticker?.invalidate(); ticker = nil
        player.stop()
        NSSound(named: "Glass")?.play()
        updateEars()
        controller.open(takeFocus: false, place: .playing)   // never steal typing from another app
    }

    private func syncSound() {
        if let sound, isRunning { player.play(sound, volume: volume) } else { player.stop() }
    }

    private func updateEars() {
        guard let timer else { controller.focusEars = .none; return }
        let text = timer.phase == .finished ? "Done" : Self.format(displaySeconds)
        let last = timer.isRunning && timer.mode != .stopwatch && displaySeconds < 60
        // The ears show how much of this session is left (or the stopwatch's place in the hour).
        let progress: Double = if let target = timer.targetSeconds, target > 0 {
            displaySeconds / target
        } else {
            displaySeconds.truncatingRemainder(dividingBy: 3600) / 3600
        }
        let rounded = (progress * 120).rounded() / 120   // ~3° steps: the ears don't redraw every second for nothing
        controller.focusEars = .focus(text: text, paused: timer.phase == .paused, lastMinute: last, progress: rounded)
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }
}
