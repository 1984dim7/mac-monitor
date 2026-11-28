// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Monitor",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CMonitor",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]
        ),
        .executableTarget(
            name: "Monitor",
            dependencies: ["CMonitor"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
