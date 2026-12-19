import AppKit
import SwiftUI

/// Borderless, transparent, non-activating panel that sits on top of the menu bar, over the notch.
final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Lets the first click on a button act immediately, without "activating" the panel first.
final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum NotchGeometry {
    /// The built-in display (the one with the notch) if present, otherwise the main screen.
    static func targetScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// Size of the physical notch, or a fake one on screens without a notch.
    static func notchSize(on screen: NSScreen) -> (size: CGSize, physical: Bool) {
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            return (CGSize(width: width, height: screen.safeAreaInsets.top), true)
        }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return (CGSize(width: 190, height: menuBar > 0 ? menuBar : 24), false)
    }
}

/// Places the panel over the notch and decides, from the pointer position, whether it receives clicks.
@MainActor
final class IslandWindowController {
    private let panel = NotchPanel()
    private let env: AppEnvironment
    private var tracker: Timer?
    private var wasPressed = false
    private var pressBeganInside = false
    /// Private always-on-top Space that keeps the island still while switching desktops.
    private let sticky = StickySpace()
    private var isPinned = false

    /// The panel is a fixed canvas large enough for the open island; only the island area is interactive.
    private let canvas = CGSize(width: 820, height: 340)

    init(env: AppEnvironment) {
        self.env = env
        let root = LocalizedRoot { IslandView() }
            .environment(env)
            .environment(\.colorScheme, .dark)
        let host = IslandHostingView(rootView: root)
        host.sizingOptions = []
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        panel.contentView = host

        reposition()
        panel.orderFrontRegardless()
        applySpacePinning()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applySpacePinning() }
        }

        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        tracker = timer
    }

    /// Moves the panel into (or out of) the sticky Space according to the "stay fixed" setting.
    private func applySpacePinning() {
        guard let sticky else { return }
        let want = Prefs.pinAcrossSpaces.isOn
        guard want != isPinned else { return }
        isPinned = want
        if want {
            sticky.add(panel)
        } else {
            sticky.remove(panel)
            // Re-order so the window server puts it back on the current desktop(s).
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    /// Debug aid: renders the panel into a PNG without needing Screen Recording access.
    func snapshot(to path: String) {
        guard let view = panel.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    private func reposition() {
        guard let screen = NotchGeometry.targetScreen() else { return }
        let notch = NotchGeometry.notchSize(on: screen)
        env.island.notchSize = notch.size
        env.island.hasPhysicalNotch = notch.physical
        let frame = NSRect(
            x: screen.frame.midX - canvas.width / 2,
            y: screen.frame.maxY - canvas.height,
            width: canvas.width, height: canvas.height
        )
        panel.setFrame(frame, display: true)
    }

    /// Interactive island rectangle in screen coordinates.
    private func hotRect() -> NSRect {
        let size = env.islandSize()
        let frame = panel.frame
        let extraRight = env.secondaryBubbleWidth
        let pad: CGFloat = env.island.mode == .closed ? 6 : 2
        return NSRect(
            x: frame.midX - size.width / 2 - pad,
            y: frame.maxY - size.height - pad,
            width: size.width + 2 * pad + extraRight,
            height: size.height + pad + 1 // +1 so the very top pixel row counts
        )
    }

    private let isSnapshotRun = ProcessInfo.processInfo.environment["TN_SNAPSHOT"] != nil

    private func trackPointer() {
        guard !isSnapshotRun else { return }
        let point = NSEvent.mouseLocation
        let inside = hotRect().contains(point)
        let pressed = NSEvent.pressedMouseButtons & 1 == 1
        if pressed && !wasPressed { pressBeganInside = inside }
        wasPressed = pressed

        let externalDrag = pressed && !pressBeganInside
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        env.island.updatePointer(inside: inside, pressed: pressed, externalDrag: externalDrag)
    }
}
