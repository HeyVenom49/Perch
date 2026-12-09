import CoreAudio
import Foundation

/// Small throwing wrappers over Core Audio property calls, shared by the levels tap and per-app volume.
enum CA {
    static func processObject(for pid: pid_t) throws(AudioTapError) -> AudioObjectID {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try CA.check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                             UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object),
                  "translate PID to process object")
        return object
    }

    static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                _ step: String) throws(AudioTapError) -> T {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        let p = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<T>.size, alignment: MemoryLayout<T>.alignment)
        defer { p.deallocate() }
        try CA.check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, p), step)
        return p.load(as: T.self)
    }

    static func readCF(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               _ step: String) throws(AudioTapError) -> CFString {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        try CA.check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value), step)
        guard let value else { throw AudioTapError(step: step, status: OSStatus(kAudioHardwareBadObjectError)) }
        return value.takeRetainedValue()
    }

    static func check(_ status: OSStatus, _ step: String) throws(AudioTapError) {
        guard status == noErr else { throw AudioTapError(step: step, status: status) }
    }
}
