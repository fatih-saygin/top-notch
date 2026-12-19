import Foundation
import IOKit.ps

/// Battery level and power source, pushed by IOKit's power-source notification.
@MainActor @Observable
final class BatteryMonitor {
    private(set) var level = 100
    private(set) var isCharging = false
    private(set) var isPluggedIn = false
    private(set) var hasBattery = false

    @ObservationIgnored var onPlugChange: ((Bool, Int) -> Void)?
    @ObservationIgnored var onLowBattery: ((Int) -> Void)?
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private var warnedLow = false
    @ObservationIgnored private var started = false

    func start() {
        read()
        started = true
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { monitor.read() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
            source = src
        }
    }

    func read() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let newLevel = desc[kIOPSCurrentCapacityKey] as? Int ?? level
            let plugged = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let charging = desc[kIOPSIsChargingKey] as? Bool ?? false

            let plugChanged = started && plugged != isPluggedIn
            if level != newLevel { level = newLevel }
            if isCharging != charging { isCharging = charging }
            if isPluggedIn != plugged { isPluggedIn = plugged }
            hasBattery = true

            if plugChanged { onPlugChange?(plugged, newLevel) }
            let threshold = PrefNumber.lowBatteryLevel.intValue
            if !plugged, newLevel <= threshold, !warnedLow {
                warnedLow = true
                onLowBattery?(newLevel)
            }
            if plugged || newLevel > threshold + 5 { warnedLow = false }
            return
        }
    }
}
