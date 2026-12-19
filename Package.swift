// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "TopNotch",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure, UI-free logic that can be unit tested.
        .target(name: "IslandCore", path: "Sources/IslandCore"),
        // The menu bar app itself.
        .executableTarget(
            name: "TopNotch",
            dependencies: ["IslandCore"],
            path: "Sources/TopNotch",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("EventKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        // Unit checks (XCTest / Swift Testing macros need full Xcode): `swift run IslandCoreChecks`
        .executableTarget(name: "IslandCoreChecks", dependencies: ["IslandCore"], path: "Sources/IslandCoreChecks"),
    ]
)
