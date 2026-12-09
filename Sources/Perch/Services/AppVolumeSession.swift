import AudioToolbox
import CoreAudio
import Foundation
import os
import PerchCore

/// The level an app plays at, shared between the main thread (slider) and Core Audio's real-time thread.
final class GainBox: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<Float>(initialState: 1)
    private let signal = OSAllocatedUnfairLock<Bool>(initialState: false)
    var target: Float {
        get { lock.withLock { $0 } }
        set { lock.withLock { $0 = newValue } }
    }
    /// The tap has delivered real (non-zero) sound at least once; a declined permission only ever delivers zeros.
    var sawSignal: Bool {
        get { signal.withLock { $0 } }
        set { signal.withLock { $0 = newValue } }
    }
}

/// One turned-down app: a muted-when-tapped tap on its processes in a private aggregate device with the current
/// output, whose IO proc plays the tap back × gain. Tearing it down (or Perch exiting) gives the app its sound back.
final class AppVolumeSession {
    let gain = GainBox()
    let startedAt = Date()
    private var tapUUID = UUID()
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var running = false

    private init() {}
    deinit { tearDown() }

    static func start(processes: [AudioObjectID], outputUID: String, gain: Float) throws(AudioTapError) -> AppVolumeSession {
        let session = AppVolumeSession()
        session.gain.target = gain
        let desc = Self.description(processes, uuid: session.tapUUID)

        var tap = AudioObjectID(kAudioObjectUnknown)
        try CA.check(AudioHardwareCreateProcessTap(desc, &tap), "create app tap")
        session.tapID = tap
        let tapUID: CFString = try CA.readCF(tap, kAudioTapPropertyUID, "read tap UID")

        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Perch app volume",
            kAudioAggregateDeviceUIDKey: "local.perch.appvol.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: tapUID as String]],
        ]
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        try CA.check(AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregate), "create app aggregate")
        session.aggregateID = aggregate

        var proc: AudioDeviceIOProcID?
        try CA.check(AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil, makeIOBlock(session.gain)), "create app IO proc")
        session.procID = proc
        // The output device's own inputs (a headset mic) come first in the aggregate's input, the tap last. Switch
        // everything but the tap off, so starting IO never opens the mic or drops AirPods into call mode.
        if let proc { try Self.useOnlyTapInput(aggregate, proc) }
        try CA.check(AudioDeviceStart(aggregate, proc), "start app aggregate")
        session.running = true
        return session
    }

    /// Points the tap at a new set of processes (a new Brave tab helper) without stopping it, so the app never
    /// plays a moment at full volume. Throws when Core Audio won't retarget; the caller then rebuilds.
    func update(processes: [AudioObjectID]) throws(AudioTapError) {
        var desc = Self.description(processes, uuid: tapUUID)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyDescription, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        try CA.check(AudioObjectSetPropertyData(tapID, &addr, 0, nil, UInt32(MemoryLayout<CATapDescription>.size), &desc),
                     "retarget app tap")
    }

    private static func description(_ processes: [AudioObjectID], uuid: UUID) -> CATapDescription {
        let desc = CATapDescription(stereoMixdownOfProcesses: processes)
        desc.uuid = uuid
        desc.name = "Perch app volume"
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped
        return desc
    }

    private static func useOnlyTapInput(_ aggregate: AudioObjectID, _ proc: AudioDeviceIOProcID) throws(AudioTapError) {
        var streamsAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput,
                                                     mElement: kAudioObjectPropertyElementMain)
        var bytes: UInt32 = 0
        try CA.check(AudioObjectGetPropertyDataSize(aggregate, &streamsAddr, 0, nil, &bytes), "count input streams")
        let count = Int(bytes) / MemoryLayout<AudioStreamID>.size
        let usage = AppVolumeRules.inputStreamUsage(streamCount: count, tapStreams: 1)
        guard usage.contains(false) else { return }   // only the tap: nothing to switch off
        let offset = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn)!
        let size = offset + count * MemoryLayout<UInt32>.size
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<AudioHardwareIOProcStreamUsage>.alignment)
        defer { raw.deallocate() }
        raw.storeBytes(of: unsafeBitCast(proc, to: UnsafeMutableRawPointer.self), as: UnsafeMutableRawPointer.self)
        raw.storeBytes(of: UInt32(count), toByteOffset: MemoryLayout<UnsafeMutableRawPointer>.size, as: UInt32.self)
        for (i, on) in usage.enumerated() {
            raw.storeBytes(of: on ? UInt32(1) : 0, toByteOffset: offset + i * MemoryLayout<UInt32>.size, as: UInt32.self)
        }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyIOProcStreamUsage, mScope: kAudioDevicePropertyScopeInput,
                                              mElement: kAudioObjectPropertyElementMain)
        try CA.check(AudioObjectSetPropertyData(aggregate, &addr, 0, nil, UInt32(size), raw), "switch off device inputs")
    }

    /// Stop IO, destroy the IO proc, the aggregate and the tap (unmuting the app). Safe to call repeatedly.
    func tearDown() {
        if running, aggregateID != kAudioObjectUnknown { AudioDeviceStop(aggregateID, procID); running = false }
        if let proc = procID, aggregateID != kAudioObjectUnknown { AudioDeviceDestroyIOProcID(aggregateID, proc) }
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

    /// Real-time: copy the tap's stereo (the last live input stream; device inputs are switched off) into the first
    /// two output channels × gain, ramped over a few ms so slider moves don't click; silence the rest. No allocation;
    /// one unfair-lock read per buffer, plus one write the first time sound arrives.
    private static func makeIOBlock(_ gainBox: GainBox) -> AudioDeviceIOBlock {
        var current: Float = gainBox.target
        var heard = false
        return { _, input, _, output, _ in
            let target = gainBox.target
            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let outputs = UnsafeMutableAudioBufferListPointer(output)
            var tap: (UnsafeMutablePointer<Float>, Int, Int)?   // (base, channels, frames)
            for buf in inputs {
                guard let data = buf.mData?.assumingMemoryBound(to: Float.self), buf.mNumberChannels > 0 else { continue }
                let ch = Int(buf.mNumberChannels)
                tap = (data, ch, Int(buf.mDataByteSize) / MemoryLayout<Float>.size / ch)
            }
            if !heard, let tap {
                for i in 0..<(tap.1 * tap.2) where tap.0[i] != 0 { heard = true; gainBox.sawSignal = true; break }
            }
            var frames = 0
            var outCh = 0
            for buf in outputs {
                guard let data = buf.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let ch = Int(buf.mNumberChannels)
                let n = Int(buf.mDataByteSize) / MemoryLayout<Float>.size / max(1, ch)
                frames = n
                let ramp = max(1, min(n, 256))
                let step = (target - current) / Float(ramp)
                for c in 0..<ch {
                    // Left from the tap's first channel, right from its second (or the first, for mono).
                    let srcCh: Int? = outCh == 0 ? 0 : (outCh == 1 ? min(1, (tap?.1 ?? 1) - 1) : nil)
                    var g = current
                    for i in 0..<n {
                        g = i < ramp ? g + step : target
                        if let tap, let sc = srcCh, i < tap.2 { data[i * ch + c] = tap.0[i * tap.1 + sc] * g } else { data[i * ch + c] = 0 }
                    }
                    outCh += 1
                }
            }
            if frames > 0 { current = target }
        }
    }
}
