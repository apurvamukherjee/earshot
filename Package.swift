// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Earshot",
    // Process taps, the API that lets Earshot hear one app at a time, arrived in 14.2.
    platforms: [.macOS("14.2")],
    targets: [
        // Where a sound sits and how it is changed: no Core Audio devices, no AppKit, so `swift test` covers it.
        .target(name: "EarshotCore"),
        .executableTarget(
            name: "Earshot",
            dependencies: ["EarshotCore"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-dead_strip"])]
        ),
        .testTarget(name: "EarshotCoreTests", dependencies: ["EarshotCore"]),
    ]
)
