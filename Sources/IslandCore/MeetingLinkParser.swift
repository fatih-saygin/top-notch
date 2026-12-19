import Foundation

/// Finds a video-meeting join link inside free text (calendar URL, location or notes).
public enum MeetingLinkParser {
    public enum Service: String, Sendable {
        case googleMeet = "Google Meet"
        case zoom = "Zoom"
        case teams = "Microsoft Teams"
        case faceTime = "FaceTime"
        case webex = "Webex"
    }

    private static let patterns: [(Service, String)] = [
        (.googleMeet, #"https://meet\.google\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}"#),
        (.zoom, #"https://(?:[\w-]+\.)*zoom\.us/(?:j|my|w|wc/join)/[^\s<>"')]+"#),
        (.teams, #"https://teams\.microsoft\.com/l/meetup-join/[^\s<>"')]+"#),
        (.teams, #"https://teams\.live\.com/meet/[^\s<>"')]+"#),
        (.faceTime, #"https://facetime\.apple\.com/join[^\s<>"')]+"#),
        (.webex, #"https://(?:[\w-]+\.)*webex\.com/(?:meet|join|[\w-]+/j\.php)[^\s<>"')]*"#),
    ]

    public struct Match: Equatable, Sendable {
        public let service: Service
        public let url: URL
    }

    /// Returns the first meeting link found, scanning the texts in order.
    public static func find(in texts: [String?]) -> Match? {
        for text in texts.compactMap({ $0 }) where !text.isEmpty {
            for (service, pattern) in patterns {
                if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]),
                   let url = URL(string: String(text[range])) {
                    return Match(service: service, url: url)
                }
            }
        }
        return nil
    }

    /// Detects an in-progress web meeting from a browser tab URL.
    public static func webCallService(forTabURL url: String) -> Service? {
        let checks: [(Service, String)] = [
            (.googleMeet, #"meet\.google\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}"#),
            (.teams, #"teams\.(?:microsoft|live)\.com/.*(?:meetup-join|meet|v2)"#),
            (.zoom, #"zoom\.us/wc/"#),
        ]
        for (service, pattern) in checks
        where url.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return service
        }
        return nil
    }
}
