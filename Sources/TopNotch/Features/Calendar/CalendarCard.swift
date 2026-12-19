import SwiftUI

struct CalendarCard: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = env.prefsVersion
        let calendar = env.calendar
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.abbreviated))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.red)
                Spacer()
            }
            if !calendar.hasAccess {
                Spacer(minLength: 0)
                Button(calendar.accessDenied ? LocalizedStringKey("Open Settings") : LocalizedStringKey("Grant calendar access")) {
                    if calendar.accessDenied {
                        PermissionLinks.open(.calendars)
                    } else {
                        calendar.requestAccess()
                    }
                }
                .controlSize(.small)
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else if calendar.items.isEmpty {
                Spacer(minLength: 0)
                Text("No upcoming events").font(.system(size: 11)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else {
                ForEach(calendar.items.prefix(3)) { item in
                    EventRow(item: item)
                }
                Spacer(minLength: 0)
            }
        }
        .card()
    }
}

private struct EventRow: View {
    @Environment(AppEnvironment.self) private var env
    let item: CalendarService.Item

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(item.start, format: .dateTime.hour().minute())
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            if item.meeting != nil, Prefs.controlJoinMeetings.isOn {
                Button("Join") { env.calendar.open(item) }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.mini)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { env.calendar.open(item) }
    }
}
