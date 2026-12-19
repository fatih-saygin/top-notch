import AppKit
import IslandCore
import SwiftUI

/// Owns every feature service and decides what the island shows (the "activity manager").
@MainActor @Observable
final class AppEnvironment {
    let island = IslandState()
    let battery = BatteryMonitor()
    let media = MediaController()
    let volume = VolumeMonitor()
    let brightness = BrightnessMonitor()
    let timer = TimerStore()
    let calendar = CalendarService()
    let shelf = ShelfStore()
    let calls = CallMonitor()

    /// Bumped whenever UserDefaults change so views re-read Prefs.
    private(set) var prefsVersion = 0

    @ObservationIgnored var openSettings: () -> Void = {}
    @ObservationIgnored var openOnboarding: () -> Void = {}

    func start() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.prefsVersion += 1 }
        }

        battery.onPlugChange = { [weak self] plugged, level in
            guard Prefs.battery.isOn, Prefs.peekCharging.isOn else { return }
            self?.island.showPeek(plugged ? .charging(level) : .unplugged(level), duration: 2.5)
        }
        battery.onLowBattery = { [weak self] level in
            guard Prefs.battery.isOn, Prefs.peekLowBattery.isOn else { return }
            self?.island.showPeek(.lowBattery(level), duration: 3.5)
        }
        volume.onChange = { [weak self] value, muted in
            guard Prefs.volumeHUD.isOn else { return }
            self?.island.showPeek(.volume(value, muted: muted), duration: 1.6)
        }
        brightness.onChange = { [weak self] value in
            guard Prefs.brightnessHUD.isOn else { return }
            self?.island.showPeek(.brightness(value), duration: 1.6)
        }
        media.onTrackChange = { [weak self] in
            guard let self, Prefs.media.isOn, Prefs.peekTrack.isOn, self.island.mode == .closed else { return }
            self.island.showPeek(.track, duration: 2.8)
        }
        timer.onFinish = { [weak self] in
            guard Prefs.timer.isOn else { return }
            self?.island.showPeek(.timerDone, duration: 5)
        }
        calendar.onMeetingSoon = { [weak self] item, minutes in
            guard Prefs.calendar.isOn, Prefs.peekMeeting.isOn else { return }
            self?.island.showPeek(.meetingSoon(title: item.title, minutes: minutes), duration: 5)
        }
        calls.onCallStarted = { [weak self] app in
            guard Prefs.calls.isOn, Prefs.peekCallStarted.isOn else { return }
            self?.island.showPeek(.callStarted(name: app.name, symbol: app.symbol), duration: 3)
        }

        battery.start()
        media.start()
        volume.start()
        brightness.start()
        timer.start()
        // During first-run setup the assistant asks for calendar access on its permissions page.
        calendar.start(requestAccess: Prefs.calendar.isOn && Onboarding.isCompleted)
        calls.start()
    }

    // MARK: - Activities

    /// Live activities currently running, highest priority first.
    var activities: [ActivityKind] {
        _ = prefsVersion
        var set = Set<ActivityKind>()
        if Prefs.calls.isOn, calls.activeCall != nil { set.insert(.call) }
        if Prefs.privacyIndicator.isOn, calls.micActive || calls.cameraActive { set.insert(.privacy) }
        if Prefs.timer.isOn, timer.isActive { set.insert(.timer) }
        if Prefs.media.isOn, media.isPlaying, media.track != nil { set.insert(.media) }
        return ActivityKind.ordered(set)
    }

    // MARK: - Layout

    /// Width of each compact side area (left/right of the physical notch).
    var compactSideWidth: CGFloat { island.notchSize.height + 26 }

    func topRadius(for mode: IslandMode) -> CGFloat { mode == .open ? 14 : 8 }
    func bottomRadius(for mode: IslandMode) -> CGFloat { mode == .open ? 26 : (mode == .peek ? 18 : 12) }

    /// Full size of the black island shape (including the small "ears" at the top corners).
    func islandSize() -> CGSize {
        let n = island.notchSize
        let mode = island.mode
        let ears = 2 * topRadius(for: mode)
        switch mode {
        case .open:
            return CGSize(width: openWidth, height: n.height + 152)
        case .peek:
            return CGSize(width: max(n.width + 170, 360), height: n.height + 42)
        case .closed:
            var w = n.width + ears
            var h = n.height
            if !activities.isEmpty { w += 2 * compactSideWidth }
            if island.isHovering { w += 14; h += 4 }
            return CGSize(width: w, height: h)
        }
    }

    /// Width of the open island. Wide enough that the cards beside each other never overflow
    /// (an overflowing row is centered and its outer cards get cut by the rounded sides).
    var openWidth: CGFloat { max(island.notchSize.width + 500, 720) }

    /// Whether the second activity is shown as a small bubble beside the island.
    var showsSecondaryBubble: Bool {
        _ = prefsVersion
        return island.mode == .closed && activities.count > 1 && Prefs.secondaryBubble.isOn
    }

    /// Extra width on the right used by the secondary "bubble" when two activities run.
    var secondaryBubbleWidth: CGFloat {
        showsSecondaryBubble ? island.notchSize.height + 6 : 0
    }
}
