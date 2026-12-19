import Foundation

public enum DurationFormat {
    /// 75 -> "1:15", 3725 -> "1:02:05". Negative values clamp to 0.
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// Parses numbers coming back from AppleScript, which may use a locale decimal comma ("12,5").
    public static func parseNumber(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
}

/// The kinds of live activities, in priority order (highest first).
public enum ActivityKind: Int, CaseIterable, Comparable, Sendable {
    case call = 0, privacy, timer, media

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Picks which activities are shown. `call` hides the passive `privacy` indicator.
    public static func ordered(_ active: Set<ActivityKind>) -> [ActivityKind] {
        var set = active
        if set.contains(.call) { set.remove(.privacy) }
        return set.sorted()
    }
}
