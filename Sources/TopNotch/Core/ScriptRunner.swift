import Foundation

/// Runs AppleScript on one background serial queue.
///
/// Sending an Apple event can block for a long time — most notably while macOS shows the
/// "allow TopNotch to control Spotify?" Automation prompt — so it must never run on the
/// main thread, or the island would freeze. NSAppleScript is only used from this one queue.
final class ScriptRunner: @unchecked Sendable {
    static let shared = ScriptRunner()

    private let queue = DispatchQueue(label: "topnotch.applescript", qos: .userInitiated)
    private var cache: [String: NSAppleScript] = [:] // touched only on `queue`

    /// Executes `source`. Call only from inside `perform`.
    func run(_ source: String) -> NSAppleEventDescriptor? {
        dispatchPrecondition(condition: .onQueue(queue))
        let script: NSAppleScript
        if let cached = cache[source] {
            script = cached
        } else {
            guard let s = NSAppleScript(source: source) else { return nil }
            if cache.count > 64 { cache.removeAll() }
            cache[source] = s
            script = s
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        return error == nil ? result : nil
    }

    /// Runs `work` on the script queue, then delivers its result on the main actor.
    func perform<T>(_ work: @escaping (ScriptRunner) -> T, then completion: @escaping @MainActor (T) -> Void) {
        queue.async {
            let result = work(self)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { completion(result) }
            }
        }
    }
}
