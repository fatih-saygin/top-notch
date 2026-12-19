import AppKit
import SwiftUI

enum IslandMode: Equatable { case closed, peek, open }
enum IslandTab: Equatable { case home, shelf }

/// Short-lived notifications that pop out of the notch and go back in by themselves.
enum PeekKind: Equatable {
    case volume(Float, muted: Bool)
    case brightness(Float)
    case charging(Int)
    case unplugged(Int)
    case lowBattery(Int)
    case timerDone
    case meetingSoon(title: String, minutes: Int)
    case callStarted(name: String, symbol: String)
    case track

    var isHUD: Bool {
        switch self {
        case .volume, .brightness: return true
        default: return false
        }
    }
}

/// UI state of the island: closed / peeking / open, plus pointer tracking.
@MainActor @Observable
final class IslandState {
    var mode: IslandMode = .closed
    var peek: PeekKind?
    var tab: IslandTab = .home
    var notchSize = CGSize(width: 190, height: 32)
    var hasPhysicalNotch = true
    var isHovering = false
    var isDropTargeted = false

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)

    @ObservationIgnored private var peekWork: DispatchWorkItem?
    @ObservationIgnored private var hoverSince: Date?
    @ObservationIgnored private var leaveSince: Date?

    func showPeek(_ kind: PeekKind, duration: TimeInterval = 2.2) {
        guard mode != .open else { return }
        // Rapid HUD updates just change the value; don't restart the spring each tick.
        if mode == .peek, peek?.isHUD == true, kind.isHUD {
            peek = kind
        } else {
            withAnimation(Self.spring) {
                peek = kind
                mode = .peek
            }
        }
        peekWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.mode == .peek else { return }
            withAnimation(Self.spring) {
                self.mode = .closed
                self.peek = nil
            }
        }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func open(tab: IslandTab? = nil) {
        peekWork?.cancel()
        if mode != .open, Prefs.haptics.isOn {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        withAnimation(Self.spring) {
            if let tab { self.tab = tab }
            peek = nil
            mode = .open
        }
    }

    func close() {
        guard mode != .closed else { return }
        withAnimation(Self.spring) {
            mode = .closed
            peek = nil
            tab = .home
            isDropTargeted = false
        }
    }

    /// Called ~30 times a second by the window controller with the pointer state.
    func updatePointer(inside: Bool, pressed: Bool, externalDrag: Bool) {
        let now = Date()
        if inside {
            leaveSince = nil
            guard mode != .open else { return }
            if externalDrag && Prefs.shelf.isOn {
                open(tab: .shelf)
                return
            }
            if !isHovering { withAnimation(Self.spring) { isHovering = true } }
            if hoverSince == nil { hoverSince = now }
            if Prefs.openOnHover.isOn, !pressed, let since = hoverSince, now.timeIntervalSince(since) > max(0.05, PrefNumber.hoverDelay.value) {
                open()
            }
        } else {
            hoverSince = nil
            if isHovering { withAnimation(Self.spring) { isHovering = false } }
            guard mode == .open, !pressed else { leaveSince = nil; return }
            if leaveSince == nil { leaveSince = now }
            if let since = leaveSince, now.timeIntervalSince(since) > 0.3 {
                leaveSince = nil
                close()
            }
        }
    }
}
