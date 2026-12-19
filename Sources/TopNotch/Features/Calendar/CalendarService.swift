import AppKit
import EventKit
import IslandCore
import SwiftUI

/// Upcoming calendar events (next 24 h) with meeting-link detection and "starting soon" alerts.
@MainActor @Observable
final class CalendarService {
    struct Item: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let color: Color
        let meeting: MeetingLinkParser.Match?
    }

    private(set) var hasAccess = false
    private(set) var accessDenied = false
    private(set) var items: [Item] = []

    @ObservationIgnored var onMeetingSoon: ((Item, Int) -> Void)?
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var notified = Set<String>()
    @ObservationIgnored private var timer: Timer?

    func start(requestAccess: Bool) {
        updateStatus()
        if requestAccess && EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            self.requestAccess()
        }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        reload()
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.updateStatus()
                self?.reload()
            }
        }
    }

    private func updateStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        hasAccess = status == .fullAccess
        accessDenied = status == .denied || status == .restricted
    }

    func reload() {
        updateStatus()
        guard hasAccess, Prefs.calendar.isOn else {
            if !items.isEmpty { items = [] }
            return
        }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600),
                                                 end: now.addingTimeInterval(24 * 3600), calendars: nil)
        let newItems = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(6)
            .map { event in
                Item(
                    id: (event.eventIdentifier ?? UUID().uuidString) + "\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "",
                    start: event.startDate,
                    end: event.endDate,
                    color: event.calendar.map { Color(cgColor: $0.cgColor) } ?? .blue,
                    meeting: MeetingLinkParser.find(in: [event.url?.absoluteString, event.location, event.notes]))
            }
        if items != Array(newItems) { items = Array(newItems) }
        checkSoon(now: now)
    }

    /// Alerts once a few minutes before (see the setting), and once at the start of each event.
    private func checkSoon(now: Date) {
        let lead = max(1, PrefNumber.meetingLeadMinutes.intValue)
        for item in items {
            let minutes = Int((item.start.timeIntervalSince(now) / 60).rounded(.up))
            if (1...lead).contains(minutes), notified.insert(item.id + "-soon").inserted {
                onMeetingSoon?(item, minutes)
            } else if minutes <= 0, now < item.start.addingTimeInterval(60), notified.insert(item.id + "-now").inserted {
                onMeetingSoon?(item, 0)
            }
        }
    }

    /// Joins the meeting (if allowed) or opens the Calendar app (if allowed).
    func open(_ item: Item) {
        if let url = item.meeting?.url, Prefs.controlJoinMeetings.isOn {
            NSWorkspace.shared.open(url)
        } else if Prefs.controlOpenApps.isOn, let cal = URL(string: "ical://") {
            NSWorkspace.shared.open(cal)
        }
    }
}
