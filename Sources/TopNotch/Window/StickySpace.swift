import AppKit

/// Keeps a window perfectly still while the user switches desktops (Ctrl + ←/→, trackpad swipe).
///
/// A window that only has `.canJoinAllSpaces` still slides out with the old desktop and back in
/// with the new one. Putting it into a private Space that sits above every desktop (the same
/// technique other notch apps use) takes it out of that animation entirely.
///
/// The SkyLight calls are private, so they are looked up at runtime: if a future macOS drops
/// them, `StickySpace()` returns nil and the island falls back to `.canJoinAllSpaces`.
@MainActor
final class StickySpace {
    private typealias DefaultConnectionFn = @convention(c) () -> Int32
    private typealias SpaceCreateFn = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    private typealias SpaceSetLevelFn = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias SpacesFn = @convention(c) (Int32, CFArray) -> Int32
    private typealias WindowsSpacesFn = @convention(c) (Int32, CFArray, CFArray) -> Void

    private let connection: Int32
    private let space: UInt64
    private let addWindows: WindowsSpacesFn
    private let removeWindows: WindowsSpacesFn

    init?() {
        let paths = [
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
        ]
        let handles = paths.compactMap { dlopen($0, RTLD_NOW) }
        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            for handle in handles {
                if let sym = dlsym(handle, name) { return unsafeBitCast(sym, to: type) }
            }
            return nil
        }
        guard let defaultConnection = symbol("_CGSDefaultConnection", as: DefaultConnectionFn.self) ?? symbol("CGSMainConnectionID", as: DefaultConnectionFn.self),
              let create = symbol("CGSSpaceCreate", as: SpaceCreateFn.self),
              let setLevel = symbol("CGSSpaceSetAbsoluteLevel", as: SpaceSetLevelFn.self),
              let show = symbol("CGSShowSpaces", as: SpacesFn.self),
              let add = symbol("CGSAddWindowsToSpaces", as: WindowsSpacesFn.self),
              let remove = symbol("CGSRemoveWindowsFromSpaces", as: WindowsSpacesFn.self)
        else { return nil }

        connection = defaultConnection()
        // Flag 1 creates a plain overlay space (other values make Finder draw desktop icons in it).
        space = create(connection, 1, nil)
        guard space != 0 else { return nil }
        _ = setLevel(connection, space, Int32.max)
        _ = show(connection, [NSNumber(value: space)] as CFArray)
        addWindows = add
        removeWindows = remove
    }

    func add(_ window: NSWindow) {
        guard window.windowNumber > 0 else { return }
        addWindows(connection, [NSNumber(value: window.windowNumber)] as CFArray, [NSNumber(value: space)] as CFArray)
    }

    func remove(_ window: NSWindow) {
        guard window.windowNumber > 0 else { return }
        removeWindows(connection, [NSNumber(value: window.windowNumber)] as CFArray, [NSNumber(value: space)] as CFArray)
    }
}
