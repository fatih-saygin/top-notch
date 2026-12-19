import SwiftUI

/// The open island: a header row beside the notch, then the Home or Shelf tab.
struct ExpandedView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = env.prefsVersion
        VStack(spacing: 8) {
            header.frame(height: env.island.notchSize.height)
            Group {
                switch env.island.tab {
                case .home: HomeTab()
                case .shelf: ShelfView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 4) {
            tabButton(.home, symbol: "house.fill")
            if Prefs.shelf.isOn {
                tabButton(.shelf, symbol: "tray.full.fill", badge: env.shelf.items.count)
            }
            Spacer(minLength: env.island.notchSize.width + 16)
            if env.battery.hasBattery, Prefs.battery.isOn {
                Text(verbatim: "\(env.battery.level)%")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                BatteryGlyph(level: env.battery.level, charging: env.battery.isPluggedIn)
                    .padding(.trailing, 4)
            }
            IconButton(symbol: "gearshape.fill", size: 11) { env.openSettings() }
        }
    }

    private func tabButton(_ tab: IslandTab, symbol: String, badge: Int = 0) -> some View {
        let selected = env.island.tab == tab
        return Button {
            withAnimation(IslandState.spring) { env.island.tab = tab }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                if badge > 0 {
                    Text(verbatim: "\(badge)").font(.system(size: 10, weight: .bold).monospacedDigit())
                }
            }
            .foregroundStyle(selected ? .white : .white.opacity(0.5))
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(Color.white.opacity(selected ? 0.16 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Cards side by side. Side cards have fixed widths; the main card takes what is left and is
/// allowed to shrink (minWidth 0), so the row never grows wider than the island.
struct HomeTab: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = env.prefsVersion
        let showCall = Prefs.calls.isOn && env.calls.activeCall != nil
        let showMain = showCall || Prefs.media.isOn
        HStack(spacing: 8) {
            if showCall {
                CallCard().frame(minWidth: 0, maxWidth: .infinity)
            } else if Prefs.media.isOn {
                NowPlayingCard().frame(minWidth: 0, maxWidth: .infinity)
            }
            if Prefs.calendar.isOn {
                CalendarCard().frame(minWidth: 0, maxWidth: showMain ? CGFloat(196) : CGFloat.infinity)
            }
            if Prefs.timer.isOn {
                TimerCard().frame(minWidth: 0, maxWidth: (showMain || Prefs.calendar.isOn) ? CGFloat(156) : CGFloat.infinity)
            }
            if !showMain && !Prefs.calendar.isOn && !Prefs.timer.isOn {
                EmptyHomeCard()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shown when every card is turned off in Settings.
private struct EmptyHomeCard: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "slider.horizontal.3").font(.system(size: 20)).foregroundStyle(.secondary)
            Text("All cards are turned off").font(.system(size: 12)).foregroundStyle(.secondary)
            Button("Open Settings") { env.openSettings() }.controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card()
    }
}
