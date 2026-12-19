import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let env = AppEnvironment()
    private var islandWindow: IslandWindowController?
    private var menuBar: MenuBarController?
    private let settings = SettingsWindowController()
    private let onboarding = OnboardingWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        env.openSettings = { [weak self] in
            guard let self else { return }
            self.settings.show(env: self.env)
        }
        env.openOnboarding = { [weak self] in
            guard let self else { return }
            self.onboarding.show(env: self.env)
        }
        // Show the island first; services may trigger permission prompts.
        islandWindow = IslandWindowController(env: env)
        menuBar = MenuBarController(env: env)
        DispatchQueue.main.async { [env] in env.start() }

        if !Onboarding.isCompleted || ProcessInfo.processInfo.environment["TN_ONBOARDING"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [env] in env.openOnboarding() }
        }

        // TN_SNAPSHOT=/path.png opens the island, saves a picture of it and quits (for design checks).
        if let path = ProcessInfo.processInfo.environment["TN_SNAPSHOT"] {
            let onboardingRun = ProcessInfo.processInfo.environment["TN_ONBOARDING"] != nil
            let keepClosed = ProcessInfo.processInfo.environment["TN_SNAPSHOT_CLOSED"] != nil
            if !onboardingRun && !keepClosed {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [env] in env.island.open() }
            }
            let delay = Double(ProcessInfo.processInfo.environment["TN_SNAPSHOT_DELAY"] ?? "") ?? 3.5
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                if onboardingRun { self?.onboarding.snapshot(to: path) } else { self?.islandWindow?.snapshot(to: path) }
                NSApp.terminate(nil)
            }
        }
    }
}

@MainActor
final class MenuBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let env: AppEnvironment

    init(env: AppEnvironment) {
        self.env = env
        super.init()
        item.button?.image = NSImage(systemSymbolName: "capsule.portrait.fill", accessibilityDescription: "Top Notch")
        item.button?.image?.isTemplate = true
        buildMenu()
        // Rebuild when the language changes.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.buildMenu() }
        }
    }

    private var menuLanguage: String?

    private func buildMenu() {
        let code = AppLanguage.current.resolvedCode
        guard code != menuLanguage else { return }
        menuLanguage = code
        let menu = NSMenu()
        let settings = NSMenuItem(title: L("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let setup = NSMenuItem(title: L("Setup Assistant…"), action: #selector(openOnboarding), keyEquivalent: "")
        setup.target = self
        menu.addItem(setup)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: L("Quit Top Notch"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        item.menu = menu
    }

    @objc private func openSettings() { env.openSettings() }
    @objc private func openOnboarding() { env.openOnboarding() }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show(env: AppEnvironment) {
        if window == nil {
            let host = NSHostingController(rootView: LocalizedRoot { SettingsView() }.environment(env))
            let w = NSWindow(contentViewController: host)
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        window?.title = L("Top Notch Settings")
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
