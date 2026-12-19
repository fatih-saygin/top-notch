import IslandCore
import SwiftUI

struct TimerCard: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let timer = env.timer
        VStack(alignment: .leading, spacing: 6) {
            Label("Timer", systemImage: "timer")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.orange)
            if timer.isRunning || timer.isPaused {
                TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                    ZStack {
                        Circle().stroke(Color.orange.opacity(0.2), lineWidth: 4)
                        Circle().trim(from: 0, to: 1 - timer.progress(at: ctx.date))
                            .stroke(Color.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(verbatim: DurationFormat.clock(timer.remaining(at: ctx.date).rounded(.up)))
                            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    }
                    .frame(width: 58, height: 58)
                    .frame(maxWidth: .infinity)
                }
                HStack(spacing: 2) {
                    Spacer()
                    IconButton(symbol: timer.isPaused ? "play.fill" : "pause.fill", size: 11, tint: .orange) {
                        timer.isPaused ? timer.resume() : timer.pause()
                    }
                    IconButton(symbol: "plus", size: 11) { timer.add(minutes: 1) }
                    IconButton(symbol: "xmark", size: 11) { timer.stop() }
                    Spacer()
                }
            } else if timer.isFinished {
                VStack(spacing: 6) {
                    Image(systemName: "bell.fill").font(.system(size: 26)).foregroundStyle(.orange)
                        .symbolEffect(.pulse, options: .repeating)
                    Button("Stop") { timer.stop() }.controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(TimerStore.presets, id: \.self) { minutes in
                        Button { timer.start(minutes: minutes) } label: {
                            Text("\(minutes) min")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 28)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.18)))
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .card()
    }
}
