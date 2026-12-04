import Foundation
import IOKit.ps
import os
import PerchCore

/// Watches the power source and shows the charging ears for 3 s when the Mac is plugged in.
/// The state at launch is only remembered (no moment at launch); Macs without a battery never fire.
@MainActor final class PowerWatcher {
    static let showFor: TimeInterval = 3
    private static let log = Logger(subsystem: "Perch", category: "power")

    private let controller: NotchController
    private let look: LookStore
    private var previous: PowerState?
    private var source: CFRunLoopSource?
    private var clearWork: DispatchWorkItem?

    init(controller: NotchController, look: LookStore) {
        self.controller = controller
        self.look = look
        previous = Self.read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        // The source lives on the main run loop, so the callback arrives on the main thread.
        if let s = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watcher = Unmanaged<PowerWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.powerChanged() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes)
            source = s
        }
    }

    isolated deinit {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    private func powerChanged() {
        guard let current = Self.read() else { previous = nil; return }
        defer { previous = current }
        guard NotchMoments.chargingStarted(previous: previous, current: current), look.settings.charging,
              case .ac(let percent, _) = current else { return }
        Self.log.info("plugged in at \(percent, privacy: .public)%")
        controller.chargingEars = percent
        clearWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.controller.chargingEars = nil }
        }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.showFor, execute: work)
    }

    /// The internal battery's charge and whether AC is providing power; nil on a Mac without a battery.
    static func read() -> PowerState? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let capacity = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let percent = Swift.min(100, Swift.max(0, max > 0 ? Int((Double(capacity) / Double(max) * 100).rounded()) : capacity))
            let providing = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String?
            if providing == kIOPMACPowerKey {
                return .ac(percent: percent, charging: d[kIOPSIsChargingKey] as? Bool ?? false)
            }
            return .battery(percent: percent)
        }
        return nil
    }
}
