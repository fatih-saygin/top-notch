import AppKit
import EventKit
import ServiceManagement
import SwiftUI

enum PermissionLinks {
    enum Pane: String {
        case calendars = "Privacy_Calendars"
        case automation = "Privacy_Automation"
        case screenRecording = "Privacy_ScreenCapture"
    }

    static func open(_ pane: Pane) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Pages of the settings window (sidebar on the left, like System Settings).
enum SettingsPage: String, CaseIterable, Identifiable {
    case general, display, notifications, controls, sources, permissions, about

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: return "General"
        case .display: return "What it shows"
        case .notifications: return "Notifications"
        case .controls: return "What it controls"
        case .sources: return "Apps"
        case .permissions: return "Permissions"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .display: return "capsule.portrait.fill"
        case .notifications: return "bell.badge.fill"
        case .controls: return "hand.tap.fill"
        case .sources: return "square.grid.2x2.fill"
        case .permissions: return "lock.fill"
        case .about: return "info.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .display: return .indigo
        case .notifications: return .red
        case .controls: return .blue
        case .sources: return .pink
        case .permissions: return .orange
        case .about: return .teal
        }
    }
}

/// Bindings straight to UserDefaults; publishing a change re-renders the settings view.
final class PrefStore: ObservableObject {
    func binding(_ pref: Prefs) -> Binding<Bool> {
        Binding(
            get: { pref.isOn },
            set: { [weak self] value in
                self?.objectWillChange.send()
                UserDefaults.standard.set(value, forKey: pref.rawValue)
            })
    }

    func number(_ pref: PrefNumber) -> Binding<Double> {
        Binding(
            get: { pref.value },
            set: { [weak self] value in
                self?.objectWillChange.send()
                UserDefaults.standard.set(value, forKey: pref.rawValue)
            })
    }

    func integer(_ pref: PrefNumber) -> Binding<Int> {
        Binding(
            get: { pref.intValue },
            set: { [weak self] value in
                self?.objectWillChange.send()
                UserDefaults.standard.set(Double(value), forKey: pref.rawValue)
            })
    }

    func resetAll() {
        objectWillChange.send()
        Prefs.resetAll()
    }
}

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env

    @StateObject private var page = ViewState(SettingsPage.general)
    @StateObject private var prefs = PrefStore()
    @StateObject private var launchAtLogin = ViewState(SMAppService.mainApp.status == .enabled)
    @StateObject private var screenRecording = ViewState(CGPreflightScreenCaptureAccess())

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(page.value.title)
                    .font(.system(size: 20, weight: .bold))
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                detail
                    .formStyle(.grouped)
                    .toggleStyle(.switch)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 720, height: 560)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsPage.allCases) { item in
                SidebarRow(page: item, selected: page.value == item) { page.value = item }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 200)
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.04))
    }

    @ViewBuilder private var detail: some View {
        switch page.value {
        case .general: generalPage
        case .display: displayPage
        case .notifications: notificationsPage
        case .controls: controlsPage
        case .sources: sourcesPage
        case .permissions: permissionsPage
        case .about: aboutPage
        }
    }

    // MARK: - Pages

    private var generalPage: some View {
        Form {
            Section {
                Picker(selection: Binding(
                    get: { AppLanguage.current },
                    set: { value in
                        prefs.objectWillChange.send()
                        AppLanguage.current = value
                    })) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(verbatim: language.nativeName).tag(language)
                    }
                } label: {
                    PrefLabel(title: "Language", subtitle: nil, symbol: "globe", color: .blue)
                }
            }

            Section {
                PrefRow("Open on hover", symbol: "cursorarrow.rays", color: .blue, isOn: prefs.binding(.openOnHover))
                if Prefs.openOnHover.isOn {
                    LabeledContent("Hover delay") {
                        HStack(spacing: 8) {
                            Slider(value: prefs.number(.hoverDelay), in: 0.05...0.8, step: 0.05)
                                .frame(width: 180)
                            Text(verbatim: String(format: "%.2f s", PrefNumber.hoverDelay.value))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
                PrefRow("Haptic feedback", symbol: "hand.point.up.braille.fill", color: .purple, isOn: prefs.binding(.haptics))
                PrefRow("Stay fixed when switching desktops",
                        subtitle: "The island stays still instead of sliding with the desktop (Ctrl + ← / →).",
                        symbol: "pin.fill", color: .orange, isOn: prefs.binding(.pinAcrossSpaces))
                Toggle(isOn: Binding(
                    get: { launchAtLogin.value },
                    set: { enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            NSSound.beep()
                        }
                        launchAtLogin.value = SMAppService.mainApp.status == .enabled
                    })) {
                    PrefLabel(title: "Launch at login", subtitle: nil, symbol: "power", color: .green)
                }
            }

            Section {
                HStack {
                    Button("Run setup assistant again") { env.openOnboarding() }
                    Spacer()
                    Button("Reset all settings", role: .destructive) { prefs.resetAll() }
                }
            }
        }
    }

    private var displayPage: some View {
        Form {
            Section {
                PrefRow("Now Playing", subtitle: "Artwork and equalizer beside the notch, player card when open.",
                        symbol: "music.note", color: .pink, isOn: prefs.binding(.media))
                PrefRow("Calls", subtitle: "Call timer beside the notch and a call card.",
                        symbol: "phone.fill", color: .green, isOn: prefs.binding(.calls))
                PrefRow("Microphone & camera indicator", subtitle: "Orange / green dot while they are in use.",
                        symbol: "mic.fill", color: .orange, isOn: prefs.binding(.privacyIndicator))
                PrefRow("Timer", symbol: "timer", color: .orange, isOn: prefs.binding(.timer))
                PrefRow("Calendar", subtitle: "Today's next events in the open island.",
                        symbol: "calendar", color: .red, isOn: prefs.binding(.calendar))
                PrefRow("Battery & charging", symbol: "battery.75percent", color: .green, isOn: prefs.binding(.battery))
                PrefRow("File shelf", subtitle: "Drop files on the notch to park them.",
                        symbol: "tray.full.fill", color: .blue, isOn: prefs.binding(.shelf))
            } header: {
                Text("Features")
            }

            Section {
                PrefRow("Volume", symbol: "speaker.wave.2.fill", color: .gray, isOn: prefs.binding(.volumeHUD))
                PrefRow("Brightness", symbol: "sun.max.fill", color: .yellow, isOn: prefs.binding(.brightnessHUD))
            } header: {
                Text("Volume & brightness HUD")
            }

            Section {
                PrefRow("Show two activities at once",
                        subtitle: "The second activity appears as a small bubble next to the island.",
                        symbol: "circle.grid.2x1.fill", color: .indigo, isOn: prefs.binding(.secondaryBubble))
            } header: {
                Text("Layout")
            }
        }
    }

    private var notificationsPage: some View {
        Form {
            Section {
                PrefRow("New song", subtitle: "Pops out when the track changes.",
                        symbol: "music.note", color: .pink, isOn: prefs.binding(.peekTrack))
                    .disabled(!Prefs.media.isOn)
                PrefRow("Charger plugged / unplugged", symbol: "bolt.fill", color: .green, isOn: prefs.binding(.peekCharging))
                    .disabled(!Prefs.battery.isOn)
                PrefRow("Low battery", symbol: "battery.25percent", color: .red, isOn: prefs.binding(.peekLowBattery))
                    .disabled(!Prefs.battery.isOn)
                if Prefs.battery.isOn && Prefs.peekLowBattery.isOn {
                    Picker("Warn at", selection: prefs.integer(.lowBatteryLevel)) {
                        ForEach([10, 15, 20, 30], id: \.self) { level in
                            Text("\(level)%").tag(level)
                        }
                    }
                }
                PrefRow("Meeting starts soon", symbol: "calendar.badge.clock", color: .red, isOn: prefs.binding(.peekMeeting))
                    .disabled(!Prefs.calendar.isOn)
                if Prefs.calendar.isOn && Prefs.peekMeeting.isOn {
                    Picker("Remind me", selection: prefs.integer(.meetingLeadMinutes)) {
                        ForEach([1, 5, 10, 15], id: \.self) { minutes in
                            Text("\(minutes) min before").tag(minutes)
                        }
                    }
                }
                PrefRow("Call started", symbol: "phone.arrow.up.right.fill", color: .green, isOn: prefs.binding(.peekCallStarted))
                    .disabled(!Prefs.calls.isOn)
                PrefRow("Timer sound", subtitle: "Chime when the timer ends.",
                        symbol: "speaker.wave.3.fill", color: .orange, isOn: prefs.binding(.timerSound))
                    .disabled(!Prefs.timer.isOn)
            } footer: {
                Text("Short notifications that pop out of the notch and go back in by themselves.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var controlsPage: some View {
        Form {
            Section {
                PrefRow("Playback", subtitle: "Play / pause, next and previous in Spotify and Music.",
                        symbol: "playpause.fill", color: .pink, isOn: prefs.binding(.controlPlayback))
                PrefRow("Seek", subtitle: "Jump in the song by clicking the progress bar.",
                        symbol: "slider.horizontal.below.rectangle", color: .pink, isOn: prefs.binding(.controlSeek))
                PrefRow("Microphone mute", subtitle: "Mute the microphone system-wide during a call.",
                        symbol: "mic.slash.fill", color: .red, isOn: prefs.binding(.controlMicMute))
                PrefRow("Open apps", subtitle: "Bring up the music player, the call app or Calendar.",
                        symbol: "arrow.up.forward.app.fill", color: .blue, isOn: prefs.binding(.controlOpenApps))
                PrefRow("Join meetings", subtitle: "Join button for Meet, Zoom, Teams… links in calendar events.",
                        symbol: "video.fill", color: .green, isOn: prefs.binding(.controlJoinMeetings))
                PrefRow("AirDrop", subtitle: "Send files on the shelf with AirDrop.",
                        symbol: "airplayaudio", color: .cyan, isOn: prefs.binding(.controlAirDrop))
            } footer: {
                Text("When a control is off, the island only shows the information and its button disappears.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var sourcesPage: some View {
        Form {
            Section {
                PrefRow("Spotify", symbol: "music.note.list", color: .green, isOn: prefs.binding(.sourceSpotify))
                PrefRow("Apple Music", symbol: "music.note", color: .pink, isOn: prefs.binding(.sourceMusic))
            } header: {
                Text("Music")
            } footer: {
                Text("The island never launches a player by itself; it only reads the ones already open.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                PrefRow("Call apps", subtitle: "FaceTime, WhatsApp, Zoom, Teams, Discord, Slack, Telegram…",
                        symbol: "phone.fill", color: .green, isOn: prefs.binding(.callNativeApps))
                PrefRow("Browser tabs", subtitle: "Google Meet, Teams and Zoom in the browser (needs Automation access).",
                        symbol: "globe", color: .blue, isOn: prefs.binding(.callBrowserTabs))
            } header: {
                Text("Calls")
            }
        }
    }

    private var permissionsPage: some View {
        Form {
            Section {
                permissionRow("Calendar", granted: env.calendar.hasAccess) {
                    if env.calendar.accessDenied { PermissionLinks.open(.calendars) } else { env.calendar.requestAccess() }
                }
                permissionRow("Screen Recording (call window titles, optional)", granted: screenRecording.value) {
                    if !CGRequestScreenCaptureAccess() { PermissionLinks.open(.screenRecording) }
                    screenRecording.value = CGPreflightScreenCaptureAccess()
                }
                permissionRow("Automation (Spotify, Music, browsers)", granted: nil) {
                    PermissionLinks.open(.automation)
                }
            } footer: {
                Text("macOS asks for Automation access the first time the island talks to Spotify, Music or a browser.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var aboutPage: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    IconBadge(symbol: "capsule.portrait.fill", color: .black, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "Top Notch").font(.system(size: 15, weight: .semibold))
                        Text(verbatim: "v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"))
                            .foregroundStyle(.secondary)
                        Text(verbatim: "© 2026 Fatih Saygın · GPL-3.0")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func permissionRow(_ title: LocalizedStringKey, granted: Bool?, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            if let granted {
                Label(granted ? "Granted" : "Not granted",
                      systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(granted ? .green : .orange)
                    .labelStyle(.iconOnly)
            }
            if granted != true {
                Button("Open Settings", action: action).controlSize(.small)
            }
        }
    }
}

// MARK: - Building blocks

/// A setting with a colored icon, a title and an optional one-line explanation.
struct PrefRow: View {
    var title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var symbol: String
    var color: Color
    var isOn: Binding<Bool>

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, symbol: String, color: Color, isOn: Binding<Bool>) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.color = color
        self.isOn = isOn
    }

    var body: some View {
        Toggle(isOn: isOn) {
            PrefLabel(title: title, subtitle: subtitle, symbol: symbol, color: color)
        }
    }
}

struct PrefLabel: View {
    var title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var symbol: String
    var color: Color

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// System Settings style rounded square with a white symbol.
struct IconBadge: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(color.gradient))
    }
}

private struct SidebarRow: View {
    let page: SettingsPage
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconBadge(symbol: page.symbol, color: page.color, size: 20)
                Text(page.title).font(.system(size: 13))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.25) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
