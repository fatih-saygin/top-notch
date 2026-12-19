import SwiftUI

struct CallCard: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = env.prefsVersion
        let calls = env.calls
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.green.opacity(0.18))
                Image(systemName: calls.activeCall?.symbol ?? "phone.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.green)
                    .symbolEffect(.pulse, options: .repeating)
            }
            .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(verbatim: calls.activeCall?.name ?? "").font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    // Same equalizer as Now Playing, in call green.
                    Waveform(color: .green, playing: true, maxHeight: 12)
                }
                HStack(spacing: 6) {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                    CallDurationText(start: calls.callStart)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.green)
                    if calls.cameraActive {
                        Image(systemName: "video.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    if Prefs.controlMicMute.isOn || calls.micMuted {
                        CallActionButton(symbol: calls.micMuted ? "mic.slash.fill" : "mic.fill",
                                         tint: calls.micMuted ? Color.red : Color.white.opacity(0.18),
                                         help: calls.micMuted ? LocalizedStringKey("Unmute") : LocalizedStringKey("Mute")) { calls.toggleMute() }
                    }
                    if Prefs.controlOpenApps.isOn {
                        CallActionButton(symbol: "arrow.up.forward.app", tint: Color.white.opacity(0.18), help: "Show app") {
                            calls.showCallApp()
                        }
                    }
                }
                .padding(.top, 4)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        .card()
    }
}

/// Round call control (mute, show app) with a tooltip; compact so the card fits in any language.
private struct CallActionButton: View {
    var symbol: String
    var tint: Color
    var help: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Text(help))
    }
}
