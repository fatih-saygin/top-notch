import AppKit

/// Countdown timer that survives app restarts.
@MainActor @Observable
final class TimerStore {
    private(set) var endDate: Date?
    private(set) var pausedRemaining: TimeInterval?
    private(set) var total: TimeInterval = 0
    private(set) var finishedAt: Date?

    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private var ticker: Timer?
    private let defaults = UserDefaults.standard

    var isRunning: Bool { endDate != nil }
    var isPaused: Bool { pausedRemaining != nil }
    var isFinished: Bool { finishedAt != nil }
    var isActive: Bool { isRunning || isPaused || isFinished }

    static let presets: [Int] = [1, 5, 10, 25]

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        if let endDate { return max(0, endDate.timeIntervalSince(date)) }
        return 0
    }

    /// 0…1 progress of the elapsed time.
    func progress(at date: Date = Date()) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, 1 - remaining(at: date) / total))
    }

    func start() {
        if let end = defaults.object(forKey: "timer.end") as? Date {
            total = defaults.double(forKey: "timer.total")
            endDate = end
        }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    func start(minutes: Int) { start(seconds: TimeInterval(minutes * 60)) }

    func start(seconds: TimeInterval) {
        finishedAt = nil
        pausedRemaining = nil
        total = seconds
        endDate = Date().addingTimeInterval(seconds)
        persist()
    }

    func pause() {
        guard let endDate else { return }
        pausedRemaining = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        persist()
    }

    func resume() {
        guard let pausedRemaining else { return }
        endDate = Date().addingTimeInterval(pausedRemaining)
        self.pausedRemaining = nil
        persist()
    }

    func add(minutes: Int) {
        let extra = TimeInterval(minutes * 60)
        total += extra
        if let endDate { self.endDate = endDate.addingTimeInterval(extra) }
        if let pausedRemaining { self.pausedRemaining = pausedRemaining + extra }
        persist()
    }

    func stop() {
        endDate = nil
        pausedRemaining = nil
        finishedAt = nil
        total = 0
        persist()
    }

    private func tick() {
        if let endDate, endDate <= Date() {
            self.endDate = nil
            finishedAt = Date()
            persist()
            if Prefs.timerSound.isOn { NSSound(named: "Glass")?.play() }
            onFinish?()
        }
        if let finishedAt, Date().timeIntervalSince(finishedAt) > 10 {
            self.finishedAt = nil
        }
    }

    private func persist() {
        defaults.set(endDate, forKey: "timer.end")
        defaults.set(total, forKey: "timer.total")
    }
}
