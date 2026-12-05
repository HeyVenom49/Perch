import AppKit
import AudioToolbox
import CoreAudio
import Observation
import os
import PerchCore

/// Live bar heights from what the Mac is playing, via a Core Audio process tap.
///
/// Start sequence: own PID → process object → global stereo tap excluding Perch →
/// private tap-only aggregate device (no hardware sub-devices, so no mic input) → IO proc on Core Audio's real-time thread.
/// The IO proc only mixes to mono and copies into a preallocated ring under an unfair lock;
/// a main-actor timer (≤ 30 Hz, ≤ 8 Hz with Reduce Motion) runs the FFT and shaping.
@MainActor @Observable final class AudioLevels {
    /// Shaped bands, or nil when Perch should fall back to procedural motion.
    private(set) var levels: [Float]?
    /// Live levels have failed across a retry (most likely no audio-capture permission); drives the settings note.
    private(set) var failed = false
    /// Set by wiring: visualiser setting on, music playing and bars visible.
    /// Starting and stopping the tap are synchronous Core Audio calls, so neither runs on the change itself
    /// (that is usually an open or close animation): stop waits `stopDelay` and start waits `startDelay`,
    /// and either is cancelled if `wanted` flips back first.
    var wanted = false {
        didSet {
            guard wanted != oldValue else { return }
            scheduleTransition()
        }
    }
    static let startDelay: Duration = .milliseconds(500)
    static let stopDelay: Duration = .seconds(2)

    static let bands = 24
    /// A tap that stays silent this long while music plays is suspect (a declined permission hands back silence).
    static let silentFailAfter: TimeInterval = 5
    static let fftSize = 1024
    private static let log = Logger(subsystem: "Perch", category: "audio")

    @ObservationIgnored private var session: TapSession?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var analyzer = SpectrumAnalyzer(fftSize: AudioLevels.fftSize)
    @ObservationIgnored private var shaper = SpectrumShaper(bands: AudioLevels.bands, sampleRate: 48_000, fftSize: AudioLevels.fftSize)
    @ObservationIgnored private var lastTick: Date?
    /// When the raw input went silent while levels were wanted; nil while there's sound.
    @ObservationIgnored private var silentSince: Date?
    /// Start errors and suspicious silences: when to retry and when to show the note.
    @ObservationIgnored private var retry = AudioRetryPolicy()
    @ObservationIgnored private var probing = false
    @ObservationIgnored private var probeTask: Task<Void, Never>?
    @ObservationIgnored private var mono = [Float](repeating: 0, count: AudioLevels.fftSize)
    /// A delayed start or stop waiting to run (see `wanted`).
    @ObservationIgnored private var transition: Task<Void, Never>?

    private func scheduleTransition() {
        transition?.cancel()
        transition = nil
        if wanted {
            guard session == nil else { return }   // a pending stop was just cancelled: keep the running tap
            transition = Task { [weak self] in
                try? await Task.sleep(for: Self.startDelay)
                guard let self, !Task.isCancelled, self.wanted else { return }
                self.transition = nil
                self.start()
            }
        } else {
            guard session != nil, !probing else { return }
            transition = Task { [weak self] in
                try? await Task.sleep(for: Self.stopDelay)
                guard let self, !Task.isCancelled, !self.wanted, !self.probing else { return }
                self.transition = nil
                self.stop()
            }
        }
    }

    /// The visualiser was switched off: forget failures and back-off, so the settings note goes away
    /// and switching it on again starts fresh.
    func visualiserTurnedOff() {
        probeTask?.cancel()
        probeTask = nil
        probing = false
        retry.reset()
        syncFailed()
        transition?.cancel()
        transition = nil
        stop()   // a settings click, not an animation: no need to wait
    }

    /// The user just switched the visualiser on: run the tap for about a second so macOS asks for
    /// permission right after the click, then tear down unless something already wants levels.
    func probe() {
        retry.reset()
        syncFailed()
        probeTask?.cancel()
        probing = true
        start()
        probeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            self.probing = false
            if !self.wanted { self.stop() }
        }
    }

    /// The track changed: a good moment to retry a failed tap (still at most once a minute).
    func trackChanged() {
        if wanted, session == nil { start() }
    }

    private func start() {
        // After a failure, retry at most once a minute per cause (probe clears the back-off).
        guard session == nil, retry.mayStart(now: Date()) else { return }
        do {
            let s = try TapSession.start(ringSize: Self.fftSize)
            session = s
            shaper = SpectrumShaper(bands: Self.bands, sampleRate: s.sampleRate, fftSize: Self.fftSize)
            analyzer = SpectrumAnalyzer(fftSize: Self.fftSize)
            lastTick = nil
            silentSince = nil
            startTimer()
            Self.log.info("tap started at \(s.sampleRate, privacy: .public) Hz")
        } catch {
            Self.log.error("tap failed: \(error.description, privacy: .public)")
            retry.failed(.startError, now: Date())
            syncFailed()
            levels = nil
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        silentSince = nil
        if levels != nil { levels = nil }
        guard let s = session else { return }
        session = nil
        s.tearDown()
        Self.log.info("tap stopped")
    }

    private func startTimer() {
        timer?.invalidate()
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let t = Timer(timeInterval: reduce ? 1.0 / 8 : 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard let s = session else { return }
        let now = Date()
        let dt = lastTick.map { now.timeIntervalSince($0) } ?? 1.0 / 30
        lastTick = now
        mono.withUnsafeMutableBufferPointer { s.ring.copyLatest(into: $0) }
        guard let mags = analyzer.magnitudes(mono: mono) else { return }
        let shaped = shaper.push(magnitudes: mags, dt: dt)
        if shaper.audible, retry.suspended {
            Self.log.info("tap hears audio again; failures cleared")
            retry.reset()
            syncFailed()
        }
        if suspectSilence(now: now) { return }
        // A bare probe, a silent stream or an unconfirmed retry publishes nothing: the bars stay procedural.
        let next = LevelsGate.publishes(silent: shaper.isSilent, wanted: wanted, probing: probing,
                                        suspended: retry.suspended) ? shaped : nil
        if next != levels { levels = next }
    }

    /// `wanted` means the visualiser is on and music is playing, so a tap that stays silent is suspect
    /// (a declined permission hands back zeros, but so does a quiet intro or a muted player): stop it,
    /// keep the procedural bars and retry later.
    private func suspectSilence(now: Date) -> Bool {
        guard wanted, !shaper.audible else { silentSince = nil; return false }
        guard let since = silentSince else { silentSince = now; return false }
        guard now.timeIntervalSince(since) >= Self.silentFailAfter else { return false }
        Self.log.error("tap silent for \(Self.silentFailAfter, privacy: .public) s while music plays; retrying later")
        retry.failed(.silence, now: now)
        syncFailed()
        stop()
        return true
    }

    /// The settings note follows the policy: only a failure that outlasted a retry shows it.
    private func syncFailed() {
        let note = retry.showsNote
        guard note != failed else { return }
        failed = note
        if note { Self.log.error("live levels failed again after a retry; showing the settings note") }
    }
}

/// Errors from Core Audio, carrying the step that failed and its OSStatus.
struct AudioTapError: Error, CustomStringConvertible {
    let step: String
    let status: OSStatus
    var description: String { "\(step) (OSStatus \(status))" }
}

/// Mono samples written by the real-time IO proc and read by the main-actor timer.
/// Preallocated; the lock is held only for a short copy.
final class SampleRing: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock()
    private let buffer: UnsafeMutablePointer<Float>
    private let size: Int
    private var write = 0

    init(size: Int) {
        self.size = size
        buffer = .allocate(capacity: size)
        buffer.initialize(repeating: 0, count: size)
    }

    deinit { buffer.deallocate() }

    /// Real-time thread: mix every channel of every buffer to mono and append.
    func append(_ list: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        guard let first = buffers.first, first.mNumberChannels > 0, first.mData != nil else { return }
        let frames = Int(first.mDataByteSize) / (MemoryLayout<Float>.size * Int(first.mNumberChannels))
        guard frames > 0 else { return }
        var totalChannels = 0
        for b in buffers { totalChannels += Int(b.mNumberChannels) }
        let gain = 1 / Float(max(totalChannels, 1))
        lock.withLockUnchecked {
            for f in 0..<frames {
                var sum: Float = 0
                for b in buffers {
                    guard let data = b.mData else { continue }
                    let ch = Int(b.mNumberChannels)
                    let count = Int(b.mDataByteSize) / MemoryLayout<Float>.size
                    let p = data.assumingMemoryBound(to: Float.self)
                    for c in 0..<ch where f * ch + c < count { sum += p[f * ch + c] }
                }
                buffer[write] = sum * gain
                write = write + 1 == size ? 0 : write + 1
            }
        }
    }

    /// Main actor: the newest `out.count` samples, oldest first.
    func copyLatest(into out: UnsafeMutableBufferPointer<Float>) {
        lock.withLockUnchecked {
            let n = min(out.count, size)
            var r = (write - n + size) % size
            for i in 0..<n {
                out[i] = buffer[r]
                r = r + 1 == size ? 0 : r + 1
            }
        }
    }
}

/// One running tap: process tap → private aggregate device → IO proc. Torn down exactly once.
final class TapSession {
    let ring: SampleRing
    private(set) var sampleRate: Double = 48_000
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var running = false

    private init(ring: SampleRing) { self.ring = ring }

    deinit { tearDown() }

    static func start(ringSize: Int) throws(AudioTapError) -> TapSession {
        // Perch plays no audio of its own, so if Core Audio has no process object for it there is nothing
        // to exclude: tap everything rather than fail.
        let own = try processObject(for: getpid())
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: own == kAudioObjectUnknown ? [] : [own])
        desc.uuid = UUID()
        desc.name = "Perch levels"
        desc.isPrivate = true
        desc.muteBehavior = .unmuted

        let session = TapSession(ring: SampleRing(size: ringSize))
        var tap = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateProcessTap(desc, &tap), "create process tap")
        session.tapID = tap

        // Anything that throws from here tears the partial session down via deinit.
        let format: AudioStreamBasicDescription = try read(tap, kAudioTapPropertyFormat, "read tap format")
        guard format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32 else {
            throw AudioTapError(step: "unexpected tap format", status: OSStatus(kAudioHardwareUnsupportedOperationError))
        }
        if format.mSampleRate > 0 { session.sampleRate = format.mSampleRate }
        let tapUID: CFString = try readCF(tap, kAudioTapPropertyUID, "read tap UID")

        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Perch levels",
            kAudioAggregateDeviceUIDKey: "local.perch.levels.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            // Tap-only on purpose: no hardware sub-device, so the aggregate has no mic/line input
            // streams and every input buffer the IO proc sees is the tap's output mix.
            kAudioAggregateDeviceSubDeviceListKey: [] as [[String: Any]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true,
                                               kAudioSubTapUIDKey: tapUID as String]],
        ]
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregate), "create aggregate device")
        session.aggregateID = aggregate

        var proc: AudioDeviceIOProcID?
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil, makeIOBlock(session.ring)), "create IO proc")
        session.procID = proc
        try check(AudioDeviceStart(aggregate, proc), "start device")
        session.running = true
        return session
    }

    /// Stop IO, destroy the IO proc, the aggregate device and the tap. Safe to call repeatedly.
    func tearDown() {
        if running, aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            running = false
        }
        if let proc = procID, aggregateID != kAudioObjectUnknown {
            AudioDeviceDestroyIOProcID(aggregateID, proc)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    /// Built outside any actor so the block carries no main-actor isolation check; it runs on the
    /// real-time IO thread and only touches the ring.
    private static func makeIOBlock(_ ring: SampleRing) -> AudioDeviceIOBlock {
        { _, input, _, _, _ in ring.append(input) }
    }

    private static func processObject(for pid: pid_t) throws(AudioTapError) -> AudioObjectID {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                             UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object),
                  "translate PID to process object")
        return object
    }

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                _ step: String) throws(AudioTapError) -> T {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        let p = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<T>.size, alignment: MemoryLayout<T>.alignment)
        defer { p.deallocate() }
        try check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, p), step)
        return p.load(as: T.self)
    }

    private static func readCF(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               _ step: String) throws(AudioTapError) -> CFString {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        try check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value), step)
        guard let value else { throw AudioTapError(step: step, status: OSStatus(kAudioHardwareBadObjectError)) }
        return value.takeRetainedValue()
    }

    private static func check(_ status: OSStatus, _ step: String) throws(AudioTapError) {
        guard status == noErr else { throw AudioTapError(step: step, status: status) }
    }
}
