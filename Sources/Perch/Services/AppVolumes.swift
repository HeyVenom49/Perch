import AppKit
import CoreAudio
import os
import PerchCore

/// Per-app levels (remembered by bundle ID) and the sessions that apply them. Only apps below 100 % or muted
/// get a session; everything else is left alone. Core Audio work runs on one serial queue, off the main thread.
@MainActor @Observable final class AppVolumes {
    private(set) var levels: AppVolumeLevels
    /// Apps whose session couldn't start (most likely no audio-capture permission): their row shows a note.
    private(set) var failed: Set<String> = []

    @ObservationIgnored private weak var list: AppAudioList?
    @ObservationIgnored private let outputs: AudioOutputs
    @ObservationIgnored private let engine = Engine()
    nonisolated private static let log = Logger(subsystem: "Perch", category: "appvolume")

    init(outputs: AudioOutputs) {
        let d = UserDefaults.standard
        levels = AppVolumeLevels(levels: d.dictionary(forKey: "appVolume.levels") as? [String: Double] ?? [:],
                                 muted: Set(d.stringArray(forKey: "appVolume.muted") ?? []))
        self.outputs = outputs
        outputs.onOutputChanged = { [weak self] in self?.reconcile() }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.engine.stopAll() }
        }
    }

    /// Connects the live app list (it needs our levels to decide which rows stay, so it's made after us).
    func attach(_ list: AppAudioList) {
        self.list = list
        list.onChanged = { [weak self] in self?.reconcile() }
        reconcile()
    }

    /// While dragging only the gain changes; a session starts or stops only when crossing 100 % or muting.
    func setLevel(_ level: Double, for id: String) {
        let before = levels
        levels.set(level, for: id)
        guard levels != before else { return }
        save()
        applyChange(id, before: before)
    }

    func toggleMute(_ id: String) {
        let before = levels
        levels.toggleMute(id)
        save()
        applyChange(id, before: before)
    }

    private func applyChange(_ id: String, before: AppVolumeLevels) {
        let wasOn = AppVolumeRules.needsSession(level: before.level(id), muted: before.muted.contains(id), running: true)
        let isOn = AppVolumeRules.needsSession(level: levels.level(id), muted: levels.muted.contains(id), running: true)
        // Touching a failed app's level is a retry (permission may have been granted since).
        if failed.contains(id) { failed.remove(id); reconcile() }
        if wasOn && isOn {
            engine.setGain(Float(levels.effectiveGain(id)), for: id)
        } else {
            reconcile()
        }
        list?.refilter()
    }

    private func save() {
        UserDefaults.standard.set(levels.levels, forKey: "appVolume.levels")
        UserDefaults.standard.set(Array(levels.muted).sorted(), forKey: "appVolume.muted")
    }

    /// Works out which running apps need a session and hands that to the engine.
    private func reconcile() {
        guard let list else { return }
        var wants: [String: Engine.Want] = [:]
        var turnedDown = false
        for app in list.allApps {
            let level = levels.level(app.id), muted = levels.muted.contains(app.id)
            if AppVolumeRules.needsSession(level: level, muted: muted, running: true) { turnedDown = true }
            guard !failed.contains(app.id),
                  AppVolumeRules.needsSession(level: level, muted: muted, running: true, quietFor: list.quietFor(app.id)) else { continue }
            let objects = list.processObjects(for: app)
            guard !objects.isEmpty else { continue }
            wants[app.id] = Engine.Want(objects: objects, pids: app.pids, gain: Float(levels.effectiveGain(app.id)))
        }
        // While anything is turned down, check once a second for long idles and silent (blocked) taps.
        if turnedDown, monitor == nil {
            monitor = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } else if !turnedDown {
            monitor?.invalidate(); monitor = nil
        }
        let uid = Self.deviceUID(outputs.current)
        engine.apply(wants, outputUID: uid) { [weak self] newlyFailed in
            MainActor.assumeIsolated {
                guard let self, !newlyFailed.isSubset(of: self.failed) else { return }
                self.failed.formUnion(newlyFailed)
            }
        }
    }

    @ObservationIgnored private var monitor: Timer?

    /// Idle sessions stop (reconcile applies `idleLimit`); a playing app whose tap has stayed silent is a declined
    /// permission: hand it its sound back and show the note.
    private func tick() {
        guard let list else { return }
        reconcile()
        engine.silentSessions { [weak self] silent in
            MainActor.assumeIsolated {
                guard let self else { return }
                let blocked = silent.filter { id, age in
                    AppVolumeRules.captureBlocked(sawSignal: false, playingFor: min(age, list.playingFor(id)))
                }.map(\.key)
                guard !blocked.isEmpty else { return }
                Self.log.error("app volume capture silent for \(blocked, privacy: .public): treating as no permission")
                self.failed.formUnion(blocked)
                self.reconcile()
            }
        }
    }

    private static func deviceUID(_ id: AudioDeviceID) -> String? {
        guard id != 0 else { return nil }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }

    /// Owns the sessions; everything inside runs on `queue`.
    final class Engine: @unchecked Sendable {
        struct Want: Sendable, Equatable {
            var objects: [AudioObjectID]
            var pids: [Int32]
            var gain: Float
        }
        private struct Running { let session: AppVolumeSession; let pids: [Int32]; let outputUID: String }
        private let queue = DispatchQueue(label: "perch.appvolume", qos: .userInitiated)
        private var sessions: [String: Running] = [:]

        /// Brings sessions in line with what's wanted (see `AppVolumeRules.sessionChange`): never off-then-on, so an
        /// app is never heard at full volume in between. Reports apps whose session couldn't start.
        func apply(_ wants: [String: Want], outputUID: String?, done: @escaping @Sendable (Set<String>) -> Void) {
            queue.async { [self] in
                var failed: Set<String> = []
                for id in Set(sessions.keys).union(wants.keys) {
                    let r = sessions[id], want = wants[id]
                    switch AppVolumeRules.sessionChange(running: r.map { ($0.pids, $0.outputUID) }, wantPIDs: want?.pids,
                                                        outputUID: outputUID) {
                    case .keep:
                        if let want { r?.session.gain.target = want.gain }
                    case .stop:
                        r?.session.tearDown(); sessions[id] = nil
                    case .start, .moveOutput:
                        guard let want, let outputUID else { continue }
                        do {
                            let s = try AppVolumeSession.start(processes: want.objects, outputUID: outputUID, gain: want.gain)
                            r?.session.tearDown()   // the new one is already holding the app
                            sessions[id] = Running(session: s, pids: want.pids, outputUID: outputUID)
                        } catch {
                            AppVolumes.log.error("app volume for \(id, privacy: .public) failed: \(String(describing: error), privacy: .public)")
                            r?.session.tearDown(); sessions[id] = nil
                            failed.insert(id)
                        }
                    case .updateProcesses:
                        guard let want, let r, let outputUID else { continue }
                        do {
                            try r.session.update(processes: want.objects)
                            sessions[id] = Running(session: r.session, pids: want.pids, outputUID: r.outputUID)
                            r.session.gain.target = want.gain
                        } catch {
                            // Core Audio wouldn't retarget: build a new session first, then drop the old one.
                            if let s = try? AppVolumeSession.start(processes: want.objects, outputUID: outputUID, gain: want.gain) {
                                r.session.tearDown()
                                sessions[id] = Running(session: s, pids: want.pids, outputUID: outputUID)
                            }
                        }
                    }
                }
                DispatchQueue.main.async { done(failed) }
            }
        }

        /// Sessions that haven't delivered any sound yet, with how long they've been running.
        func silentSessions(_ done: @escaping @Sendable ([String: TimeInterval]) -> Void) {
            queue.async { [self] in
                let now = Date()
                var out: [String: TimeInterval] = [:]
                for (id, r) in sessions where !r.session.gain.sawSignal { out[id] = now.timeIntervalSince(r.session.startedAt) }
                DispatchQueue.main.async { done(out) }
            }
        }

        func setGain(_ gain: Float, for id: String) {
            queue.async { [self] in sessions[id]?.session.gain.target = gain }
        }

        /// On quit: hand every app its sound back before Perch goes.
        func stopAll() {
            queue.sync { [self] in
                for r in sessions.values { r.session.tearDown() }
                sessions = [:]
            }
        }
    }
}
