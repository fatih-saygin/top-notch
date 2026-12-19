import AppKit
import IslandCore
import SwiftUI

/// Now Playing for Spotify and Apple Music, read through AppleScript.
/// (The system-wide MediaRemote API is closed to third-party apps since macOS 15.4.)
@MainActor @Observable
final class MediaController {
    enum Player: String, CaseIterable {
        case spotify = "com.spotify.client"
        case music = "com.apple.Music"

        var appName: String { self == .spotify ? "Spotify" : "Music" }
        /// Whether the user lets the island read this player (Settings → Sources).
        var isEnabled: Bool { self == .spotify ? Prefs.sourceSpotify.isOn : Prefs.sourceMusic.isOn }
        var notification: String { self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo" }
    }

    struct Track: Equatable {
        var title: String
        var artist: String
        var album: String
        var duration: Double
        var artworkURL: String?
    }

    private(set) var player: Player?
    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var accent: Color = .white
    @ObservationIgnored private var position: Double = 0
    @ObservationIgnored private var positionDate = Date()
    /// Bumped on every refresh so views re-read the interpolated position.
    private(set) var positionStamp = 0

    @ObservationIgnored var onTrackChange: (() -> Void)?
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var artworkKey: String?

    func start() {
        for p in Player.allCases {
            DistributedNotificationCenter.default().addObserver(forName: .init(p.notification), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    // Give the player a moment to update its scripting state.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.refresh() }
                }
            }
        }
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        refresh()
    }

    /// Current playback position, interpolated between polls.
    func position(at date: Date) -> Double {
        guard let track else { return 0 }
        let p = isPlaying ? position + date.timeIntervalSince(positionDate) : position
        return min(max(0, p), max(track.duration, 0))
    }

    // MARK: - Commands

    func playPause() {
        guard Prefs.controlPlayback.isOn else { return }
        send("playpause")
        optimisticToggle()
    }
    func next() { if Prefs.controlPlayback.isOn { send("next track") } }
    func previous() { if Prefs.controlPlayback.isOn { send("previous track") } }
    func seek(to seconds: Double) {
        guard Prefs.controlSeek.isOn else { return }
        send("set player position to \(Int(seconds))")
        position = seconds
        positionDate = Date()
        positionStamp += 1
    }

    func openPlayerApp() {
        guard Prefs.controlOpenApps.isOn, let player, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    static func launch(_ p: Player) {
        guard Prefs.controlOpenApps.isOn, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: p.rawValue) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    private func optimisticToggle() {
        position = position(at: Date())
        positionDate = Date()
        isPlaying.toggle()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.refresh() }
    }

    private func send(_ command: String) {
        guard let player, isRunning(player) else { return }
        let source = "tell application \"\(player.appName)\" to \(command)"
        ScriptRunner.shared.perform({ _ = $0.run(source) }) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.refresh() }
        }
    }

    // MARK: - Polling

    private func isRunning(_ p: Player) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: p.rawValue).isEmpty
    }

    struct Snapshot {
        var player: Player
        var playing: Bool
        var track: Track
        var position: Double
    }

    func refresh() {
        guard Prefs.media.isOn else { clear(); return }
        // Never launch a player: only ask the ones already running.
        let running = Player.allCases.filter { $0.isEnabled && isRunning($0) }
        guard !running.isEmpty else { clear(); return }
        guard !refreshing else { return }
        refreshing = true
        ScriptRunner.shared.perform({ runner in
            running.compactMap { Self.query($0, runner) }
        }) { [weak self] snapshots in
            self?.refreshing = false
            self?.apply(snapshots)
        }
    }

    private func apply(_ snapshots: [Snapshot]) {
        guard let best = snapshots.first(where: \.playing) ?? snapshots.first else { clear(); return }

        let trackChanged = best.track.title != track?.title || best.track.artist != track?.artist
        let hadTrack = track != nil
        if player != best.player { player = best.player }
        if track != best.track { track = best.track }
        if isPlaying != best.playing { isPlaying = best.playing }
        position = best.position
        positionDate = Date()
        positionStamp += 1

        if trackChanged {
            loadArtwork(for: best)
            if hadTrack && best.playing { onTrackChange?() }
        }
    }

    private func clear() {
        if track != nil { track = nil }
        if isPlaying { isPlaying = false }
        if player != nil { player = nil }
        artwork = nil
        artworkKey = nil
    }

    /// Runs on the script queue.
    nonisolated private static func query(_ p: Player, _ runner: ScriptRunner) -> Snapshot? {
        let sep = "\"|~|\""
        let duration = p == .spotify ? "((duration of t) / 1000)" : "(duration of t)"
        let artwork = p == .spotify ? "(artwork url of t)" : "\"\""
        let source = """
        tell application "\(p.appName)"
            try
                if player state is stopped then return "stopped"
                set t to current track
                return (player state as string) & \(sep) & (name of t) & \(sep) & (artist of t) & \(sep) & (album of t) & \(sep) & (\(duration) as string) & \(sep) & (player position as string) & \(sep) & \(artwork)
            on error
                return "stopped"
            end try
        end tell
        """
        guard let result = runner.run(source)?.stringValue, result != "stopped" else { return nil }
        let parts = result.components(separatedBy: "|~|")
        guard parts.count >= 7 else { return nil }
        let track = Track(
            title: parts[1], artist: parts[2], album: parts[3],
            duration: DurationFormat.parseNumber(parts[4]) ?? 0,
            artworkURL: parts[6].isEmpty ? nil : parts[6])
        return Snapshot(player: p, playing: parts[0] == "playing", track: track,
                        position: DurationFormat.parseNumber(parts[5]) ?? 0)
    }

    private func loadArtwork(for snap: Snapshot) {
        let key = "\(snap.player.rawValue)|\(snap.track.title)|\(snap.track.artist)"
        guard key != artworkKey else { return }
        artworkKey = key

        if let urlString = snap.track.artworkURL, let url = URL(string: urlString) {
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let image = NSImage(data: data) else { return }
                DispatchQueue.main.async {
                    guard let self, self.artworkKey == key else { return }
                    self.setArtwork(image)
                }
            }.resume()
        } else if snap.player == .music {
            ScriptRunner.shared.perform({ runner in
                (runner.run("tell application \"Music\" to get raw data of artwork 1 of current track")
                    ?? runner.run("tell application \"Music\" to get data of artwork 1 of current track"))?.data
            }) { [weak self] data in
                guard let self, self.artworkKey == key else { return }
                self.setArtwork(data.flatMap(NSImage.init(data:)))
            }
        } else {
            setArtwork(nil)
        }
    }

    private func setArtwork(_ image: NSImage?) {
        withAnimation(.easeInOut(duration: 0.3)) {
            artwork = image
            accent = image?.vibrantAverageColor().map(Color.init(nsColor:)) ?? .white
        }
    }
}

extension NSImage {
    /// Average color of the image, pushed toward a bright, saturated tone for use on black.
    func vibrantAverageColor() -> NSColor? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let ok = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard ok else { return nil }
        let color = NSColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.usingColorSpace(.deviceRGB)?.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        if s < 0.12 { return NSColor(white: 0.92, alpha: 1) }
        return NSColor(hue: h, saturation: max(s, 0.55), brightness: max(b, 0.85), alpha: 1)
    }
}
