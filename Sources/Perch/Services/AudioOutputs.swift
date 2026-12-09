import AudioToolbox
import CoreAudio
import Foundation
import PerchCore

/// The Mac's sound outputs (speakers, AirPods, displays, AirPlay) and which one is in use. Picking one makes it
/// the system's default output, the same as choosing it in Control Center.
@MainActor @Observable final class AudioOutputs {
    struct Device: Identifiable, Equatable {
        let id: AudioDeviceID
        let name: String
        let symbol: String
    }

    private(set) var devices: [Device] = []
    private(set) var current: AudioDeviceID = 0 { didSet { if current != oldValue { watchVolume(); onOutputChanged?() } } }
    /// Called when the default output changes (per-app volume moves its sessions to the new device).
    @ObservationIgnored var onOutputChanged: (() -> Void)?
    /// The current output's volume (0…1, empty while muted), the one the volume keys change; nil when the
    /// output has no volume of its own (some HDMI and AirPlay outputs).
    private(set) var volume: Double?

    /// The device whose volume and mute are being listened to, with the listener blocks to remove.
    @ObservationIgnored private var watched: (id: AudioDeviceID, listeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)])?

    init() {
        refresh()
        watchVolume()
        // Devices come and go (AirPods connect, a display is unplugged); the default changes from Control Center too.
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                  mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    func refresh() {
        current = Self.defaultOutput()
        devices = Self.allDevices().compactMap { id in
            guard Self.hasOutput(id), let name = Self.name(id), !name.hasPrefix("CADefaultDevice") else { return nil }
            return Device(id: id, name: name, symbol: Self.symbol(Self.transport(id), name: name))
        }
    }

    func select(_ id: AudioDeviceID) {
        var dev = id
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
                                                UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
        if status != noErr { NSLog("Perch: couldn't switch output (\(status))") }
        refresh()
    }

    // MARK: Volume

    /// Sets the Mac's output volume (dragging the bar sends every step, so the sound follows the finger).
    /// Turning it up from muted unmutes, like the volume keys.
    func setVolume(_ level: Double) {
        let id = current
        guard id != 0, Self.volumeSettable(id) else { return }
        var v = Float32(min(1, max(0, level)))
        var addr = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        let status = AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if status != noErr { NSLog("Perch: couldn't set volume (\(status))"); return }
        if v > 0, Self.muted(id) {
            var off: UInt32 = 0
            var muteAddr = Self.address(kAudioDevicePropertyMute)
            AudioObjectSetPropertyData(id, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
        }
        volume = NotchMoments.shownVolume(Double(v), muted: false)   // right away; the listener confirms
    }

    private func readVolume() {
        let id = current
        volume = NotchMoments.shownVolume(Self.mainVolume(id).map(Double.init), muted: Self.muted(id))
    }

    /// Listens to the current output's volume and mute, so the bar follows the volume keys and Control Center.
    private func watchVolume() {
        if let old = watched {
            for (addr, block) in old.listeners {
                var a = addr
                AudioObjectRemovePropertyListenerBlock(old.id, &a, .main, block)
            }
            watched = nil
        }
        let id = current
        readVolume()
        guard id != 0 else { return }
        var listeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var addr = Self.address(selector)
            guard AudioObjectHasProperty(id, &addr) else { continue }
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.readVolume() }
            }
            if AudioObjectAddPropertyListenerBlock(id, &addr, .main, block) == noErr { listeners.append((addr, block)) }
        }
        watched = (id, listeners)
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    private static func mainVolume(_ id: AudioDeviceID) -> Float32? {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard id != 0, AudioObjectHasProperty(id, &addr) else { return nil }
        var v: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &v) == noErr ? v : nil
    }

    private static func volumeSettable(_ id: AudioDeviceID) -> Bool {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(id, &addr) && AudioObjectIsPropertySettable(id, &addr, &settable) == noErr && settable.boolValue
    }

    private static func muted(_ id: AudioDeviceID) -> Bool {
        var addr = address(kAudioDevicePropertyMute)
        guard id != 0, AudioObjectHasProperty(id, &addr) else { return false }
        var m: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &m) == noErr && m != 0
    }

    // MARK: CoreAudio

    private static func allDevices() -> [AudioDeviceID] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func defaultOutput() -> AudioDeviceID {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return id
    }

    private static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
    }

    private static func name(_ id: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr, let n = name?.takeRetainedValue() else { return nil }
        return n as String
    }

    private static func transport(_ id: AudioDeviceID) -> UInt32 {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var t: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &t)
        return t
    }

    private static func symbol(_ transport: UInt32, name: String) -> String {
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            name.localizedCaseInsensitiveContains("airpods") ? "airpods" : "headphones"
        case kAudioDeviceTransportTypeAirPlay: "airplayaudio"
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI: "display"
        case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
        default: "hifispeaker"
        }
    }
}
