import IslandCore
import SwiftUI

struct NowPlayingCard: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = env.prefsVersion
        let media = env.media
        Group {
            if let track = media.track {
                HStack(spacing: 12) {
                    ArtworkView(image: media.artwork, size: 84, corner: 14)
                        .shadow(color: media.accent.opacity(0.35), radius: 10)
                        .onTapGesture { media.openPlayerApp() }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(verbatim: track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                            Spacer(minLength: 4)
                            Waveform(color: media.accent, playing: media.isPlaying, maxHeight: 12)
                        }
                        Text(verbatim: track.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                        ProgressRow()
                            .padding(.top, 4)
                        if Prefs.controlPlayback.isOn {
                            HStack(spacing: 12) {
                                Spacer(minLength: 0)
                                IconButton(symbol: "backward.fill", size: 13) { media.previous() }
                                IconButton(symbol: media.isPlaying ? "pause.fill" : "play.fill", size: 18) { media.playPause() }
                                IconButton(symbol: "forward.fill", size: 13) { media.next() }
                                Spacer(minLength: 0)
                            }
                        } else if !track.album.isEmpty {
                            Text(verbatim: track.album).font(.system(size: 11)).foregroundStyle(.tertiary).lineLimit(1)
                                .padding(.top, 6)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "music.note").font(.system(size: 22)).foregroundStyle(.secondary)
                    Text("Nothing playing").font(.system(size: 12)).foregroundStyle(.secondary)
                    if Prefs.controlOpenApps.isOn && (Prefs.sourceSpotify.isOn || Prefs.sourceMusic.isOn) {
                        HStack {
                            if Prefs.sourceSpotify.isOn {
                                Button("Spotify") { MediaController.launch(.spotify) }
                            }
                            if Prefs.sourceMusic.isOn {
                                Button("Music") { MediaController.launch(.music) }
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .card()
    }
}

/// Progress bar with elapsed / total time; click to seek.
private struct ProgressRow: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let media = env.media
        let duration = media.track?.duration ?? 0
        let canSeek = Prefs.controlSeek.isOn
        _ = media.positionStamp
        return TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let position = media.position(at: ctx.date)
            VStack(spacing: 2) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(media.accent)
                            .frame(width: duration > 0 ? geo.size.width * position / duration : 0)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        guard canSeek, duration > 0 else { return }
                        media.seek(to: duration * min(max(location.x / geo.size.width, 0), 1))
                    }
                }
                .frame(height: 5)
                HStack {
                    Text(verbatim: DurationFormat.clock(position))
                    Spacer()
                    Text(verbatim: "-" + DurationFormat.clock(duration - position))
                }
                .font(.system(size: 9, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }
}
