import AppKit

MainActor.assumeIsolated {
    Prefs.registerDefaults()
    AppLanguage.applyAtLaunch()
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory) // no Dock icon
    app.run()
}
