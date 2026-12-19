import IslandCore
import SwiftUI
import UniformTypeIdentifiers

/// Root view: the black island at the top center of the transparent panel.
struct IslandView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let mode = env.island.mode
        let size = env.islandSize()
        let activities = env.activities
        let shape = NotchShape(topRadius: env.topRadius(for: mode), bottomRadius: env.bottomRadius(for: mode))

        ZStack(alignment: .top) {
            shape.fill(Color.black)
            content(mode: mode, activities: activities)
                .padding(.horizontal, env.topRadius(for: mode))
                .frame(width: size.width, height: size.height, alignment: .top)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay {
            if env.island.isDropTargeted {
                shape.stroke(Color.accentColor.opacity(0.8), lineWidth: 2)
            }
        }
        .shadow(color: .black.opacity(mode == .open ? 0.45 : 0), radius: 14, y: 4)
        .contentShape(shape)
        .onTapGesture { if mode != .open { env.island.open() } }
        .onDrop(of: [.fileURL], isTargeted: Binding(
            get: { env.island.isDropTargeted },
            set: { env.island.isDropTargeted = $0 }
        )) { providers in
            guard Prefs.shelf.isOn else { return false }
            env.island.open(tab: .shelf)
            return env.shelf.handleDrop(providers)
        }
        .overlay(alignment: .topTrailing) {
            if env.showsSecondaryBubble, activities.count > 1 {
                SecondaryBubble(kind: activities[1])
                    .frame(width: env.island.notchSize.height, height: env.island.notchSize.height)
                    .offset(x: env.island.notchSize.height + 6)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(IslandState.spring, value: size)
        .animation(IslandState.spring, value: activities)
    }

    @ViewBuilder
    private func content(mode: IslandMode, activities: [ActivityKind]) -> some View {
        switch mode {
        case .closed:
            if let primary = activities.first {
                CompactActivityView(kind: primary)
                    .frame(height: env.island.notchSize.height)
                    .transition(.opacity)
            }
        case .peek:
            if let peek = env.island.peek {
                VStack(spacing: 0) {
                    Color.clear.frame(height: env.island.notchSize.height)
                    PeekView(kind: peek)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                }
                .transition(.opacity)
            }
        case .open:
            ExpandedView()
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        }
    }
}

// MARK: - Compact (closed) state

/// Content to the left and right of the physical notch while an activity runs.
struct CompactActivityView: View {
    @Environment(AppEnvironment.self) private var env
    var kind: ActivityKind

    var body: some View {
        let side = env.compactSideWidth
        HStack(spacing: 0) {
            leading.frame(width: side, alignment: .center)
            Spacer(minLength: 0)
            trailing.frame(width: side, alignment: .center)
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder private var leading: some View {
        let h = env.island.notchSize.height
        switch kind {
        case .media:
            ArtworkView(image: env.media.artwork, size: h - 12, corner: 5)
        case .timer:
            Image(systemName: env.timer.isFinished ? "bell.fill" : "timer")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.orange)
                .symbolEffect(.bounce, value: env.timer.isFinished)
        case .call:
            HStack(spacing: 4) {
                Image(systemName: env.calls.activeCall?.symbol ?? "phone.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.green)
                Waveform(color: .green, playing: true, bars: 3, maxHeight: 10)
            }
        case .privacy:
            Image(systemName: env.calls.cameraActive ? "video.fill" : "mic.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(env.calls.cameraActive ? .green : .orange)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch kind {
        case .media:
            Waveform(color: env.media.accent, playing: env.media.isPlaying)
        case .timer:
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(env.timer.isFinished ? "0:00" : DurationFormat.clock(env.timer.remaining(at: ctx.date).rounded(.up)))
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.orange)
            }
        case .call:
            HStack(spacing: 3) {
                if env.calls.micMuted {
                    Image(systemName: "mic.slash.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.red)
                }
                CallDurationText(start: env.calls.callStart)
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.green)
            }
        case .privacy:
            Circle()
                .fill(env.calls.cameraActive ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
        }
    }
}

/// The small second circle shown next to the island when two activities run (as on iPhone).
struct SecondaryBubble: View {
    @Environment(AppEnvironment.self) private var env
    var kind: ActivityKind

    var body: some View {
        ZStack {
            Circle().fill(Color.black)
            switch kind {
            case .media: ArtworkView(image: env.media.artwork, size: env.island.notchSize.height - 10, corner: 100)
            case .timer: Image(systemName: "timer").foregroundStyle(.orange)
            case .call: Image(systemName: "phone.fill").foregroundStyle(.green)
            case .privacy: Image(systemName: "mic.fill").foregroundStyle(.orange)
            }
        }
        .font(.system(size: 12, weight: .bold))
        .onTapGesture { env.island.open() }
    }
}

struct CallDurationText: View {
    var start: Date?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            Text(DurationFormat.clock(start.map { ctx.date.timeIntervalSince($0) } ?? 0))
        }
    }
}

// MARK: - Peek

struct PeekView: View {
    @Environment(AppEnvironment.self) private var env
    var kind: PeekKind

    var body: some View {
        HStack(spacing: 10) {
            switch kind {
            case let .volume(value, muted):
                Image(systemName: volumeSymbol(value, muted)).frame(width: 22).contentTransition(.symbolEffect(.replace))
                LevelBar(value: muted ? 0 : value, tint: .white)
                Text(verbatim: "\(muted ? 0 : Int((value * 100).rounded()))").frame(width: 28, alignment: .trailing)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
            case let .brightness(value):
                Image(systemName: "sun.max.fill").foregroundStyle(.yellow).frame(width: 22)
                LevelBar(value: value, tint: .yellow)
                Text(verbatim: "\(Int((value * 100).rounded()))").frame(width: 28, alignment: .trailing)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
            case let .charging(level):
                Text("Charging").foregroundStyle(.green)
                Spacer()
                Text(verbatim: "\(level)%").monospacedDigit()
                BatteryGlyph(level: level, charging: true, width: 28)
            case let .unplugged(level):
                Text("On battery")
                Spacer()
                Text(verbatim: "\(level)%").monospacedDigit()
                BatteryGlyph(level: level, charging: false, width: 28)
            case let .lowBattery(level):
                Text("Battery low").foregroundStyle(.red)
                Spacer()
                Text(verbatim: "\(level)%").monospacedDigit().foregroundStyle(.red)
                BatteryGlyph(level: level, charging: false, width: 28)
            case .timerDone:
                Image(systemName: "bell.and.waves.left.and.right.fill").foregroundStyle(.orange)
                    .symbolEffect(.pulse, options: .repeating)
                Text("Time's up!").foregroundStyle(.orange)
                Spacer()
                IconButton(symbol: "xmark", size: 10) { env.timer.stop() }
            case let .meetingSoon(title, minutes):
                Image(systemName: "calendar").foregroundStyle(.red)
                Text(verbatim: title).lineLimit(1)
                Spacer()
                Group {
                    if minutes <= 0 { Text("Now") } else { Text("in \(minutes) min") }
                }
                .foregroundStyle(.secondary)
            case let .callStarted(name, symbol):
                Image(systemName: symbol).foregroundStyle(.green)
                Text(verbatim: name)
                Spacer()
                Waveform(color: .green, playing: true, maxHeight: 12)
                Text("In call").foregroundStyle(.green)
            case .track:
                ArtworkView(image: env.media.artwork, size: 24, corner: 5)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: env.media.track?.title ?? "").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    Text(verbatim: env.media.track?.artist ?? "").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Waveform(color: env.media.accent, playing: true)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
    }

    private func volumeSymbol(_ v: Float, _ muted: Bool) -> String {
        if muted || v == 0 { return "speaker.slash.fill" }
        if v < 0.34 { return "speaker.wave.1.fill" }
        if v < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}
