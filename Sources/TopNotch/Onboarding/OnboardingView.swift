import AppKit
import EventKit
import ServiceManagement
import SwiftUI

/// First-run setup: language, what the island shows, how it behaves, permissions.
enum Onboarding {
    static let completedKey = "onboardingCompleted"

    static var isCompleted: Bool {
        get { UserDefaults.standard.bool(forKey: completedKey) }
        set { UserDefaults.standard.set(newValue, forKey: completedKey) }
    }

    /// True while the app runs from the disk image or from a quarantine copy (App Translocation).
    /// Launch at login and updates need the app in /Applications.
    static var isOutsideApplications: Bool {
        let path = Bundle.main.bundlePath
        return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }

    /// Copies the app to /Applications, opens that copy and quits this one.
    @MainActor
    static func moveToApplications() -> Bool {
        let fm = FileManager.default
        let destination = URL(fileURLWithPath: "/Applications").appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        do {
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.copyItem(at: Bundle.main.bundleURL, to: destination)
        } catch {
            return false
        }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: destination, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
        return true
    }
}

enum OnboardingStep: Int, CaseIterable {
    case welcome, features, behavior, permissions, done
}

struct OnboardingView: View {
    @Environment(AppEnvironment.self) private var env
    var finish: () -> Void

    @StateObject private var step = ViewState(
        OnboardingStep(rawValue: Int(ProcessInfo.processInfo.environment["TN_ONBOARDING_STEP"] ?? "") ?? 0) ?? .welcome)
    @StateObject private var prefs = PrefStore()
    @StateObject private var launchAtLogin = ViewState(true)
    @StateObject private var moveFailed = ViewState(false)

    var body: some View {
        let _ = env.prefsVersion
        VStack(spacing: 0) {
            Group {
                switch step.value {
                case .welcome: welcome
                case .features: features
                case .behavior: behavior
                case .permissions: permissions
                case .done: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step.value)

            footer
        }
        .frame(width: 580, height: 560)
        .toggleStyle(.switch)
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            IslandHero().padding(.top, 34)
            VStack(spacing: 6) {
                Text("Welcome to Top Notch").font(.system(size: 26, weight: .bold))
                Text("Live activities, controls and notifications around your MacBook's notch.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 40)

            VStack(alignment: .leading, spacing: 8) {
                Text("Language").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    ForEach(AppLanguage.allCases) { language in
                        LanguageCard(language: language, selected: AppLanguage.current == language) {
                            AppLanguage.current = language
                        }
                    }
                }
            }
            .padding(.top, 6)

            if Onboarding.isOutsideApplications {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Top Notch is not in the Applications folder").font(.system(size: 12, weight: .semibold))
                        Text(moveFailed.value
                             ? "Could not copy it. Drag the app into Applications in Finder and open it from there."
                             : "Move it there so it can open at login and keep working after you eject the disk image.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Move to Applications") {
                        if !Onboarding.moveToApplications() { moveFailed.value = true }
                    }
                    .controlSize(.small)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.12)))
                .padding(.horizontal, 40)
            }
        }
    }

    private var features: some View {
        StepPage(title: "What should the island show?",
                 subtitle: "You can change all of this later in Settings.") {
            Form {
                Section {
                    PrefRow("Now Playing", subtitle: "Spotify and Apple Music, with playback controls.",
                            symbol: "music.note", color: .pink, isOn: prefs.binding(.media))
                    PrefRow("Calls", subtitle: "FaceTime, WhatsApp, Zoom, Meet… with a call timer and mute button.",
                            symbol: "phone.fill", color: .green, isOn: prefs.binding(.calls))
                    PrefRow("Calendar", subtitle: "Today's next events and a one-click Join button.",
                            symbol: "calendar", color: .red, isOn: prefs.binding(.calendar))
                    PrefRow("Timer", symbol: "timer", color: .orange, isOn: prefs.binding(.timer))
                    PrefRow("File shelf", subtitle: "Drop files on the notch to park them.",
                            symbol: "tray.full.fill", color: .blue, isOn: prefs.binding(.shelf))
                    PrefRow("Battery & charging", symbol: "battery.75percent", color: .green, isOn: prefs.binding(.battery))
                    PrefRow("Volume & brightness HUD", symbol: "speaker.wave.2.fill", color: .gray, isOn: Binding(
                        get: { Prefs.volumeHUD.isOn || Prefs.brightnessHUD.isOn },
                        set: { value in
                            prefs.binding(.volumeHUD).wrappedValue = value
                            prefs.binding(.brightnessHUD).wrappedValue = value
                        }))
                }
            }
            .formStyle(.grouped)
        }
    }

    private var behavior: some View {
        StepPage(title: "How should it behave?",
                 subtitle: "Pick what feels right; nothing here is permanent.") {
            Form {
                Section {
                    PrefRow("Open on hover", subtitle: "Rest the pointer on the notch to open the island. When off, click it.",
                            symbol: "cursorarrow.rays", color: .blue, isOn: prefs.binding(.openOnHover))
                    PrefRow("Stay fixed when switching desktops",
                            subtitle: "The island stays still instead of sliding with the desktop (Ctrl + ← / →).",
                            symbol: "pin.fill", color: .orange, isOn: prefs.binding(.pinAcrossSpaces))
                    PrefRow("Haptic feedback", subtitle: "A light tap on the trackpad when the island opens.",
                            symbol: "hand.point.up.braille.fill", color: .purple, isOn: prefs.binding(.haptics))
                    PrefRow("Show two activities at once",
                            subtitle: "The second activity appears as a small bubble next to the island.",
                            symbol: "circle.grid.2x1.fill", color: .indigo, isOn: prefs.binding(.secondaryBubble))
                }
                Section {
                    Toggle(isOn: Binding(get: { launchAtLogin.value }, set: { launchAtLogin.value = $0 })) {
                        PrefLabel(title: "Open automatically when you log in",
                                  subtitle: Onboarding.isOutsideApplications
                                      ? "Available once the app is in the Applications folder."
                                      : "Top Notch starts quietly in the background.",
                                  symbol: "power", color: .green)
                    }
                    .disabled(Onboarding.isOutsideApplications)
                }
            }
            .formStyle(.grouped)
        }
    }

    private var permissions: some View {
        StepPage(title: "Permissions",
                 subtitle: "Top Notch only asks for what the features you turned on need.") {
            Form {
                Section {
                    PermissionRow(title: "Calendar", detail: "Show upcoming events and meeting links.",
                                  symbol: "calendar", color: .red,
                                  state: env.calendar.hasAccess ? .granted : (env.calendar.accessDenied ? .denied : .ask)) {
                        if env.calendar.accessDenied { PermissionLinks.open(.calendars) } else { env.calendar.requestAccess() }
                    }
                    .disabled(!Prefs.calendar.isOn)
                    PermissionRow(title: "Automation", detail: "Read and control Spotify / Music, find Meet tabs in the browser. macOS asks the first time it is needed.",
                                  symbol: "gearshape.2.fill", color: .gray, state: .automatic) {
                        PermissionLinks.open(.automation)
                    }
                } footer: {
                    Text("No microphone or camera access is needed: the island only reads whether they are in use.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    private var done: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
                .padding(.top, 60)
            Text("You're all set").font(.system(size: 26, weight: .bold))
            VStack(alignment: .leading, spacing: 12) {
                TipRow(symbol: "cursorarrow.rays", text: Prefs.openOnHover.isOn
                       ? "Move the pointer onto the notch to open the island."
                       : "Click the notch to open the island.")
                TipRow(symbol: "doc.on.doc", text: "Drag files onto the notch to park them on the shelf.")
                TipRow(symbol: "capsule.portrait.fill", text: "Settings live in the menu bar icon and the gear in the open island.")
            }
            .padding(.horizontal, 70)
            .padding(.top, 8)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if step.value != .welcome && step.value != .done {
                Button("Back") { go(-1) }
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item == step.value ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: item == step.value ? 18 : 6, height: 6)
                }
            }
            .animation(.spring(duration: 0.3), value: step.value)
            Spacer()
            if step.value == .done {
                Button("Start using Top Notch") { complete() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            } else {
                Button(step.value == .welcome ? "Get Started" : "Continue") { go(1) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Color.primary.opacity(0.03))
        .overlay(alignment: .top) { Divider() }
    }

    private func go(_ delta: Int) {
        guard let next = OnboardingStep(rawValue: step.value.rawValue + delta) else { return }
        if step.value == .behavior && delta > 0 { applyLaunchAtLogin() }
        withAnimation(.spring(duration: 0.35)) { step.value = next }
    }

    private func applyLaunchAtLogin() {
        guard !Onboarding.isOutsideApplications else { return }
        let service = SMAppService.mainApp
        do {
            if launchAtLogin.value, service.status != .enabled { try service.register() }
            if !launchAtLogin.value, service.status == .enabled { try service.unregister() }
        } catch {
            // Not fatal: it can be retried from Settings → General.
        }
    }

    private func complete() {
        Onboarding.isCompleted = true
        finish()
    }
}

// MARK: - Pieces

private struct StepPage<Content: View>: View {
    var title: LocalizedStringKey
    var subtitle: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 22, weight: .bold))
                Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 30)
            .padding(.top, 30)
            content
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 10)
        }
    }
}

/// A small drawing of the island over a notch, for the welcome page.
private struct IslandHero: View {
    @StateObject private var open = ViewState(false)

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [.indigo.opacity(0.55), .purple.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 260, height: 110)
            NotchShape(topRadius: 6, bottomRadius: open.value ? 18 : 10)
                .fill(Color.black)
                .frame(width: open.value ? 200 : 96, height: open.value ? 62 : 20)
                .overlay(alignment: .bottom) {
                    if open.value {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 5).fill(LinearGradient(colors: [.pink, .orange], startPoint: .top, endPoint: .bottom))
                                .frame(width: 26, height: 26)
                            VStack(alignment: .leading, spacing: 3) {
                                Capsule().fill(.white.opacity(0.9)).frame(width: 70, height: 5)
                                Capsule().fill(.white.opacity(0.4)).frame(width: 46, height: 4)
                            }
                            Spacer()
                            Waveform(color: .pink, playing: true, maxHeight: 12)
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                        .transition(.opacity)
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onAppear { animate() }
    }

    private func animate() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { open.value.toggle() }
            animate()
        }
    }
}

private struct LanguageCard: View {
    let language: AppLanguage
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(verbatim: flag).font(.system(size: 26))
                Text(verbatim: language.nativeName).font(.system(size: 12, weight: .semibold))
            }
            .frame(width: 130, height: 76)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var flag: String {
        switch language {
        case .system: return "🖥️"
        case .tr: return "🇹🇷"
        case .en: return "🇬🇧"
        }
    }
}

private struct PermissionRow: View {
    enum State { case granted, denied, ask, automatic }

    var title: LocalizedStringKey
    var detail: LocalizedStringKey
    var symbol: String
    var color: Color
    var state: State
    var action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            PrefLabel(title: title, subtitle: detail, symbol: symbol, color: color)
            Spacer(minLength: 8)
            switch state {
            case .granted:
                Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green).labelStyle(.titleAndIcon)
                    .font(.system(size: 12, weight: .medium))
            case .denied:
                Button("Open Settings", action: action).controlSize(.small)
            case .ask:
                Button("Allow", action: action).controlSize(.small).buttonStyle(.borderedProminent)
            case .automatic:
                Text("Asked when needed").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct TipRow: View {
    var symbol: String
    var text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            Text(text).font(.system(size: 13))
        }
    }
}

// MARK: - Window

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(env: AppEnvironment) {
        if window == nil {
            let root = LocalizedRoot {
                OnboardingView { [weak self] in self?.close() }
            }
            .environment(env)
            let host = NSHostingController(rootView: root)
            let w = NSWindow(contentViewController: host)
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            // Offscreen snapshots draw on white, so render them in the light appearance.
            if ProcessInfo.processInfo.environment["TN_SNAPSHOT"] != nil { w.appearance = NSAppearance(named: .aqua) }
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }

    /// Debug aid, like the island snapshot: saves the window content as a PNG.
    func snapshot(to path: String) {
        guard let view = window?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Closing the window early keeps the current (default) settings and does not ask again.
    func windowWillClose(_ notification: Notification) {
        Onboarding.isCompleted = true
    }
}
