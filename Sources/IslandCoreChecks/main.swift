// Unit checks for IslandCore that run without XCTest / Swift Testing
// (their macros are not available with Command Line Tools only).
// Run: swift run IslandCoreChecks
import Foundation
import IslandCore

var failures = 0
func check(_ condition: @autoclosure () -> Bool, _ name: String, line: Int = #line) {
    if condition() { print("✓ \(name)") } else { failures += 1; print("✗ \(name) (line \(line))") }
}

// MeetingLinkParser
let meet = MeetingLinkParser.find(in: [nil, "Join: https://meet.google.com/abc-defg-hij please"])
check(meet?.service == .googleMeet, "finds Google Meet in notes")
check(meet?.url.absoluteString == "https://meet.google.com/abc-defg-hij", "Meet URL is trimmed")
check(MeetingLinkParser.find(in: ["https://us02web.zoom.us/j/123456?pwd=x"])?.service == .zoom, "finds Zoom")
check(MeetingLinkParser.find(in: ["<https://teams.microsoft.com/l/meetup-join/19%3a>"])?.service == .teams, "finds Teams")
check(MeetingLinkParser.find(in: ["Lunch at the office", ""]) == nil, "ignores plain text")
check(MeetingLinkParser.find(in: ["https://meet.google.com/landing"]) == nil, "ignores Meet landing page")
check(MeetingLinkParser.webCallService(forTabURL: "https://meet.google.com/abc-defg-hij?authuser=0") == .googleMeet, "web call: Meet tab")
check(MeetingLinkParser.webCallService(forTabURL: "https://meet.google.com/") == nil, "web call: Meet home is not a call")
check(MeetingLinkParser.webCallService(forTabURL: "https://app.zoom.us/wc/123/join") == .zoom, "web call: Zoom web")

// DurationFormat
check(DurationFormat.clock(75) == "1:15", "clock m:ss")
check(DurationFormat.clock(3725) == "1:02:05", "clock h:mm:ss")
check(DurationFormat.clock(-4) == "0:00", "clock clamps negatives")
check(DurationFormat.parseNumber("12,5") == 12.5, "parses decimal comma")
check(DurationFormat.parseNumber(" 3.25") == 3.25, "parses decimal point")
check(DurationFormat.parseNumber("x") == nil, "rejects garbage")

// Activity priority
check(ActivityKind.ordered([.media, .timer, .call, .privacy]) == [.call, .timer, .media], "call first, hides privacy dot")
check(ActivityKind.ordered([.media, .privacy]) == [.privacy, .media], "privacy before media")

print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
exit(failures == 0 ? 0 : 1)
