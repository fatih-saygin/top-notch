import AppKit
import SwiftUI

/// Animated equalizer bars, tinted with the artwork color.
struct Waveform: View {
    var color: Color
    var playing: Bool
    var bars = 4
    var maxHeight: CGFloat = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<bars, id: \.self) { i in
                    let v = (sin(t * 6.1 + Double(i) * 1.7) + sin(t * 9.3 + Double(i) * 0.6)) / 4 + 0.5
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: playing ? 3 + CGFloat(v) * (maxHeight - 3) : 3)
                        .animation(.easeInOut(duration: 0.12), value: v)
                }
            }
            .frame(height: maxHeight)
        }
    }
}

struct ArtworkView: View {
    var image: NSImage?
    var size: CGFloat
    var corner: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(colors: [.purple.opacity(0.7), .blue.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Small battery icon drawn by hand so the fill and color follow the level.
struct BatteryGlyph: View {
    var level: Int
    var charging: Bool
    var width: CGFloat = 24

    private var tint: Color {
        if charging { return .green }
        if level <= 20 { return .red }
        return .white
    }

    var body: some View {
        let h = width * 0.48
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: h * 0.3, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
                RoundedRectangle(cornerRadius: h * 0.2, style: .continuous)
                    .fill(tint)
                    .frame(width: max(2, (width - 4) * CGFloat(level) / 100))
                    .padding(2)
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: h * 0.7, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black, radius: 1)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: width, height: h)
            RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.45)).frame(width: 1.5, height: h * 0.35)
        }
    }
}

/// Horizontal level bar used by the volume / brightness HUD.
struct LevelBar: View {
    var value: Float
    var tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                Capsule().fill(tint).frame(width: max(0, geo.size.width * CGFloat(min(max(value, 0), 1))))
            }
        }
        .frame(height: 6)
        .animation(.easeOut(duration: 0.15), value: value)
    }
}

/// Rounded translucent background for widgets in the open island.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.07)))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

/// Round icon button used throughout the island.
struct IconButton: View {
    var symbol: String
    var size: CGFloat = 15
    var tint: Color = .white
    var action: () -> Void
    @StateObject private var hovering = ViewState(false)

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size * 2, height: size * 2)
                .background(Circle().fill(Color.white.opacity(hovering.value ? 0.14 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering.value = $0 }
    }
}

/// Local view state without `@State`: in the macOS 27 SDK `@State` is a macro whose compiler
/// plugin ships only with Xcode, so a Command Line Tools build cannot use it.
final class ViewState<Value>: ObservableObject {
    @Published var value: Value
    init(_ value: Value) { self.value = value }
}
