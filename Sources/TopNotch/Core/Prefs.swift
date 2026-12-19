import Foundation

/// On/off settings stored in UserDefaults. Every toggle defaults to on.
enum Prefs: String, CaseIterable {
    // General
    case openOnHover
    case haptics
    /// Keep the island perfectly still while switching desktops.
    case pinAcrossSpaces

    // What the island shows
    case media
    case volumeHUD
    case brightnessHUD
    case battery
    case calendar
    case timer
    case shelf
    case calls
    case privacyIndicator
    /// Second activity as a small bubble beside the island.
    case secondaryBubble

    // Pop-out notifications
    case peekTrack
    case peekCharging
    case peekLowBattery
    case peekMeeting
    case peekCallStarted
    case timerSound

    // What the island may control
    case controlPlayback
    case controlSeek
    case controlMicMute
    case controlOpenApps
    case controlJoinMeetings
    case controlAirDrop

    // Sources
    case sourceSpotify
    case sourceMusic
    case callNativeApps
    case callBrowserTabs

    static func registerDefaults() {
        var defaults: [String: Any] = Dictionary(uniqueKeysWithValues: allCases.map { ($0.rawValue, true) })
        for number in PrefNumber.allCases { defaults[number.rawValue] = number.defaultValue }
        UserDefaults.standard.register(defaults: defaults)
    }

    /// Removes every stored value so the registered defaults apply again.
    static func resetAll() {
        for pref in allCases { UserDefaults.standard.removeObject(forKey: pref.rawValue) }
        for number in PrefNumber.allCases { UserDefaults.standard.removeObject(forKey: number.rawValue) }
    }

    var isOn: Bool { UserDefaults.standard.bool(forKey: rawValue) }
}

/// Numeric settings.
enum PrefNumber: String, CaseIterable {
    /// Seconds the pointer must rest on the island before it opens.
    case hoverDelay
    /// Battery percentage that triggers the low-battery warning.
    case lowBatteryLevel
    /// Minutes before an event when the "starts soon" alert appears.
    case meetingLeadMinutes

    var defaultValue: Double {
        switch self {
        case .hoverDelay: return 0.15
        case .lowBatteryLevel: return 20
        case .meetingLeadMinutes: return 5
        }
    }

    var value: Double { UserDefaults.standard.double(forKey: rawValue) }
    var intValue: Int { Int(value.rounded()) }
}
