import AppKit
import SwiftUI

struct ShelfView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = env.prefsVersion
        let shelf = env.shelf
        Group {
            if shelf.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 26))
                    Text("Drop files here").font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(env.island.isDropTargeted ? Color.accentColor : .secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        .foregroundStyle(Color.white.opacity(0.25))
                )
            } else {
                HStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(shelf.items, id: \.self) { url in
                                ShelfItemView(url: url)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                    VStack(spacing: 6) {
                        if Prefs.controlAirDrop.isOn {
                            Button { shelf.airDrop(shelf.items) } label: {
                                Label("AirDrop", systemImage: "airplayaudio")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        Button(role: .destructive) { shelf.clear() } label: {
                            Label("Clear", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .controlSize(.small)
                    .frame(width: 100)
                }
                .card()
            }
        }
    }
}

private struct ShelfItemView: View {
    @Environment(AppEnvironment.self) private var env
    let url: URL
    @StateObject private var hovering = ViewState(false)

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 48, height: 48)
            Text(verbatim: url.lastPathComponent)
                .font(.system(size: 10))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 72)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(hovering.value ? 0.1 : 0)))
        .overlay(alignment: .topTrailing) {
            if hovering.value {
                Button { env.shelf.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(.white, .gray)
                }
                .buttonStyle(.plain)
            }
        }
        .onHover { hovering.value = $0 }
        .onTapGesture(count: 2) { env.shelf.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { env.shelf.open(url) }
            Button("Show in Finder") { env.shelf.reveal(url) }
            if Prefs.controlAirDrop.isOn {
                Button("AirDrop") { env.shelf.airDrop([url]) }
            }
            Divider()
            Button("Remove") { env.shelf.remove(url) }
        }
    }
}
