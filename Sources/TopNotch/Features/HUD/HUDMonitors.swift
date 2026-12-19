import AppKit
import AudioToolbox
import CoreAudio

/// Watches the default output device's volume and mute state.
@MainActor @Observable
final class VolumeMonitor {
    private(set) var volume: Float = 0
    private(set) var isMuted = false

    @ObservationIgnored var onChange: ((Float, Bool) -> Void)?
    @ObservationIgnored private var device: AudioDeviceID?
    @ObservationIgnored private var listener: AudioObjectPropertyListenerBlock?

    func start() {
        attach()
        var addr = CoreAudioHelper.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(CoreAudioHelper.system, &addr, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.attach() }
        }
    }

    private var selectors: [AudioObjectPropertyAddress] {
        [CoreAudioHelper.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput),
         CoreAudioHelper.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)]
    }

    /// (Re)subscribe to the current default output device.
    private func attach() {
        if let old = device, let block = listener {
            for var addr in selectors { AudioObjectRemovePropertyListenerBlock(old, &addr, .main, block) }
        }
        guard let dev = CoreAudioHelper.defaultDevice(input: false) else { return }
        device = dev
        volume = CoreAudioHelper.volume(dev) ?? 0
        isMuted = CoreAudioHelper.isMuted(dev) ?? false

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.changed() }
        }
        listener = block
        for var addr in selectors { AudioObjectAddPropertyListenerBlock(dev, &addr, .main, block) }
    }

    private func changed() {
        guard let dev = device else { return }
        let v = CoreAudioHelper.volume(dev) ?? volume
        let m = CoreAudioHelper.isMuted(dev) ?? isMuted
        guard v != volume || m != isMuted else { return }
        volume = v
        isMuted = m
        onChange?(v, m)
    }
}

/// Reads the built-in display brightness through the private DisplayServices framework.
/// Polled (no permissions needed); only fast, key-press-sized jumps trigger the HUD so that
/// slow auto-brightness drift does not.
@MainActor @Observable
final class BrightnessMonitor {
    private(set) var brightness: Float = 0
    private(set) var isAvailable = false

    @ObservationIgnored var onChange: ((Float) -> Void)?
    @ObservationIgnored private var getBrightness: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastHUD = Date.distantPast

    func start() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
              let sym = dlsym(handle, "DisplayServicesGetBrightness") else { return }
        getBrightness = unsafeBitCast(sym, to: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)
        guard let value = read() else { return }
        brightness = value
        isAvailable = true

        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func builtInDisplay() -> CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetActiveDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }

    private func read() -> Float? {
        guard let fn = getBrightness else { return nil }
        var value: Float = 0
        return fn(builtInDisplay(), &value) == 0 ? value : nil
    }

    private func poll() {
        guard let value = read() else { return }
        let delta = abs(value - brightness)
        guard delta > 0.001 else { return }
        brightness = value
        // A key press moves 1/16 (≈0.0625) instantly; auto-brightness glides in tiny steps.
        // Once a HUD is showing, follow every change for a moment so the bar animates smoothly.
        if delta > 0.02 || Date().timeIntervalSince(lastHUD) < 1.0 {
            lastHUD = Date()
            onChange?(value)
        }
    }
}
