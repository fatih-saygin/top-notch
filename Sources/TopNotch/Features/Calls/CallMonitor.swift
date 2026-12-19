import AppKit
import CoreAudio
import IslandCore

/// Detects an ongoing audio/video call.
///
/// macOS gives third-party apps no access to other apps' call state, so this combines signals:
/// 1. the microphone is in use to start a call (CoreAudio, no permission needed; the camera alone is only
///    a preview); afterwards the call lasts while the call app has audio running, even when muted,
/// 2. a browser tab is on Google Meet / Teams / Zoom web (AppleScript, asks Automation once per browser),
/// 3. a known call app (FaceTime, WhatsApp, Zoom, Teams, …) has a window on screen.
@MainActor @Observable
final class CallMonitor {
    struct CallApp: Equatable {
        let name: String
        let symbol: String
        let bundleID: String?
    }

    private(set) var micActive = false
    private(set) var cameraActive = false
    private(set) var activeCall: CallApp?
    private(set) var callStart: Date?
    private(set) var micMuted = false

    @ObservationIgnored var onCallStarted: ((CallApp) -> Void)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastDetect = Date.distantPast
    @ObservationIgnored private var lastBrowserCheck = Date.distantPast
    @ObservationIgnored private var browserCall: CallApp?
    @ObservationIgnored private var savedInputVolume: Float?
    @ObservationIgnored private var scanningBrowsers = false

    private static let nativeApps: [(bundle: String, name: String, symbol: String)] = [
        ("com.apple.FaceTime", "FaceTime", "video.fill"),
        ("net.whatsapp.WhatsApp", "WhatsApp", "phone.fill"),
        ("desktop.WhatsApp", "WhatsApp", "phone.fill"),
        ("us.zoom.xos", "Zoom", "video.fill"),
        ("com.microsoft.teams2", "Teams", "video.fill"),
        ("com.microsoft.teams", "Teams", "video.fill"),
        ("com.hnc.Discord", "Discord", "headphones"),
        ("com.tinyspeck.slackmacgap", "Slack", "phone.fill"),
        ("com.skype.skype", "Skype", "phone.fill"),
        ("ru.keepcoder.Telegram", "Telegram", "phone.fill"),
        ("com.apple.TelephonyUtilities", "iPhone", "phone.fill"),
    ]

    private static let browsers: [(bundle: String, name: String, safari: Bool)] = [
        ("com.google.Chrome", "Google Chrome", false),
        ("com.apple.Safari", "Safari", true),
        ("company.thebrowser.Browser", "Arc", false),
        ("com.brave.Browser", "Brave Browser", false),
        ("com.microsoft.edgemac", "Microsoft Edge", false),
        ("com.vivaldi.Vivaldi", "Vivaldi", false),
    ]

    func start() {
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func poll() {
        guard Prefs.calls.isOn || Prefs.privacyIndicator.isOn else { return }
        let mic = CoreAudioHelper.anyMicrophoneInUse() || micMuted
        let cam = CoreAudioHelper.anyCameraInUse()
        if mic != micActive { micActive = mic }
        if cam != cameraActive { cameraActive = cam }

        // A call needs the microphone. The camera alone is not enough: FaceTime, Photo Booth and
        // others turn it on for a preview, which would otherwise start the call timer as soon as
        // the app opens. Camera-only use still shows the privacy indicator.
        guard mic else {
            // Muting the microphone and turning the camera off does not end a call: it lasts while
            // the call app still plays or records audio (you still hear the other side).
            if let call = activeCall, Prefs.calls.isOn, callAudioRunning(call) { return }
            if activeCall != nil { endCall() }
            browserCall = nil
            return
        }
        guard Prefs.calls.isOn else { return }
        // Re-identify every few seconds (cheap) so we notice a switch between apps.
        if activeCall == nil || Date().timeIntervalSince(lastDetect) > 4 {
            lastDetect = Date()
            let app = detectApp()
            if app != activeCall {
                let wasNil = activeCall == nil
                activeCall = app
                if wasNil, let app {
                    callStart = Date()
                    onCallStarted?(app)
                }
                if app == nil { callStart = nil }
            }
        }
    }

    private func endCall() {
        if micMuted { toggleMute() }
        activeCall = nil
        callStart = nil
    }

    // MARK: - Detection

    /// Whether the process behind the call (or its helpers) still has audio running.
    private func callAudioRunning(_ call: CallApp) -> Bool {
        guard let processes = CoreAudioHelper.audioProcesses() else { return false }
        var owners: [String] = []
        if let id = call.bundleID { owners.append(id) }
        if call.bundleID == "com.apple.FaceTime" || call.bundleID == "com.apple.TelephonyUtilities" {
            owners.append("com.apple.avconferenced")
        }
        return processes.contains { process in
            owners.contains { process.bundleID == $0 || process.bundleID.hasPrefix($0 + ".") }
        }
    }

    private func detectApp() -> CallApp? {
        if Prefs.callBrowserTabs.isOn {
            scanBrowsersIfNeeded()
            if let web = browserCall { return web }
        } else {
            browserCall = nil
        }
        guard Prefs.callNativeApps.isOn else { return nil }

        // Best signal (macOS 14.2+): which process is actually recording. Works even when the call
        // window is on another desktop or minimized.
        if let users = CoreAudioHelper.microphoneUsers() {
            for app in Self.nativeApps where users.contains(where: { $0 == app.bundle || $0.hasPrefix(app.bundle + ".") }) {
                return CallApp(name: app.name, symbol: app.symbol, bundleID: app.bundle)
            }
            // FaceTime and iPhone calls (Continuity) record through the conferencing daemon.
            if users.contains("com.apple.avconferenced") {
                let faceTime = "com.apple.FaceTime"
                if !NSRunningApplication.runningApplications(withBundleIdentifier: faceTime).isEmpty {
                    return CallApp(name: "FaceTime", symbol: "video.fill", bundleID: faceTime)
                }
                return CallApp(name: "iPhone", symbol: "phone.fill", bundleID: "com.apple.TelephonyUtilities")
            }
        }

        let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                       as? [[String: Any]]) ?? []
        let windowPIDs = Set(windows.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
                                .compactMap { $0[kCGWindowOwnerPID as String] as? pid_t })

        // Require a visible window: apps like WhatsApp often idle in the background, and the
        // microphone may be in use by something else (dictation, voice memos…). With no match
        // the island falls back to the plain microphone/camera privacy indicator.
        for app in Self.nativeApps {
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: app.bundle)
            where windowPIDs.contains(running.processIdentifier) {
                return CallApp(name: app.name, symbol: app.symbol, bundleID: app.bundle)
            }
        }
        return nil
    }

    /// Looks for an in-meeting browser tab in the background (AppleScript can block, e.g. on the
    /// Automation permission prompt). The result is picked up by the next poll.
    private func scanBrowsersIfNeeded() {
        guard !scanningBrowsers, Date().timeIntervalSince(lastBrowserCheck) > 5 else { return }
        lastBrowserCheck = Date()
        let running = Self.browsers.filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundle).isEmpty
        }
        guard !running.isEmpty else { browserCall = nil; return }
        scanningBrowsers = true
        ScriptRunner.shared.perform({ runner -> CallApp? in
            for browser in running {
                let source = """
                set out to ""
                tell application "\(browser.name)"
                    try
                        repeat with w in windows
                            repeat with t in tabs of w
                                set out to out & (URL of t) & linefeed
                            end repeat
                        end repeat
                    end try
                end tell
                return out
                """
                guard let urls = runner.run(source)?.stringValue else { continue }
                for line in urls.split(separator: "\n") {
                    if let service = MeetingLinkParser.webCallService(forTabURL: String(line)) {
                        return CallApp(name: service.rawValue, symbol: "video.fill", bundleID: browser.bundle)
                    }
                }
            }
            return nil
        }) { [weak self] call in
            guard let self else { return }
            self.scanningBrowsers = false
            self.browserCall = call
            self.lastDetect = .distantPast // re-identify on the next poll
        }
    }

    // MARK: - Actions

    /// Mutes the default microphone at the system level (works for every call app).
    func toggleMute() {
        // Unmuting is always allowed so a disabled setting can never leave the mic stuck muted.
        guard micMuted || Prefs.controlMicMute.isOn else { return }
        guard let input = CoreAudioHelper.defaultDevice(input: true) else { return }
        let target = !micMuted
        if CoreAudioHelper.setMuted(input, input: true, target) {
            micMuted = target
            return
        }
        // Fallback for devices without a mute control: drop the input volume to zero.
        if target {
            savedInputVolume = CoreAudioHelper.volume(input, input: true) ?? 0.75
            if CoreAudioHelper.setVolume(input, input: true, 0) { micMuted = true }
        } else {
            CoreAudioHelper.setVolume(input, input: true, savedInputVolume ?? 0.75)
            micMuted = false
        }
    }

    func showCallApp() {
        guard Prefs.controlOpenApps.isOn, let id = activeCall?.bundleID,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return }
        app.activate()
    }
}
