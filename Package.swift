// swift-tools-version: 6.2
import PackageDescription

// Applied to every Swift target, tests included (D-01, D-23).
// strictMemorySafety (SE-0458): every use of an unsafe construct must be marked `unsafe`. With the
// local gate's -warnings-as-errors, an unmarked one fails the build. Invariant 1 keeps marked ones in Sources.
let strict: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .strictMemorySafety(),
]

let package = Package(
    name: "Macroscope",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "macroscope", targets: ["macroscope"]),
        .executable(name: "macroscope-agent", targets: ["macroscope-agent"]),
        .executable(name: "macroscope-helper", targets: ["macroscope-helper"]),
        .executable(name: "macroscope-probe", targets: ["macroscope-probe"]),
        .library(name: "MacroscopeAgentKit", targets: ["MacroscopeAgentKit"]),
        .library(name: "MacroscopeClient", targets: ["MacroscopeIPC", "MacroscopeExplain", "MacroscopeCore"]),
    ],
    dependencies: [
        // Pinned exactly (D-14). 1.8.2 was the latest 1.x release on 2026-12-17 (T0.2).
        .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
    ],
    targets: [
        .target(name: "CMacroscopeSys",
                linkerSettings: [.linkedLibrary("IOReport"), .linkedFramework("IOKit"),
                                 .linkedFramework("CoreFoundation")]),
        .target(name: "MacroscopeCore", resources: [.copy("Resources/validated.json")], swiftSettings: strict),
        .target(name: "MacroscopeSources", dependencies: ["CMacroscopeSys", "MacroscopeCore"],
                swiftSettings: strict, linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "MacroscopeEngine", dependencies: ["MacroscopeSources", "MacroscopeCore"], swiftSettings: strict),
        .target(name: "MacroscopeStore", dependencies: ["MacroscopeCore"], swiftSettings: strict,
                linkerSettings: [.linkedLibrary("sqlite3")]),
        .target(name: "MacroscopeInsights", dependencies: ["MacroscopeCore", "MacroscopeStore"],
                resources: [.copy("Resources/daemons")], swiftSettings: strict),
        .target(name: "MacroscopeIPC", dependencies: ["MacroscopeCore", "MacroscopeInsights"], swiftSettings: strict),
        .target(name: "MacroscopeExplain", dependencies: ["MacroscopeCore"], swiftSettings: strict),
        .target(name: "MacroscopeLocalAI", dependencies: ["MacroscopeCore"], swiftSettings: strict),
        .target(name: "MacroscopeMCP", dependencies: ["MacroscopeIPC", "MacroscopeExplain", "MacroscopeEngine", "MacroscopeCore"], swiftSettings: strict),
        .target(name: "MacroscopeAgentKit", dependencies: ["MacroscopeEngine", "MacroscopeStore", "MacroscopeInsights",
                "MacroscopeIPC", "MacroscopeLocalAI", "MacroscopeSources", "MacroscopeCore"], swiftSettings: strict),
        .target(name: "MacroscopeCLIKit", dependencies: ["MacroscopeIPC", "MacroscopeEngine", "MacroscopeExplain",
                "MacroscopeMCP", "MacroscopeCore", .product(name: "ArgumentParser", package: "swift-argument-parser")],
                swiftSettings: strict),
        .executableTarget(name: "macroscope", dependencies: ["MacroscopeCLIKit"], swiftSettings: strict),
        .executableTarget(name: "macroscope-agent", dependencies: ["MacroscopeAgentKit"], swiftSettings: strict),
        .executableTarget(name: "macroscope-helper", dependencies: ["MacroscopeSources", "MacroscopeIPC"], swiftSettings: strict),
        .executableTarget(name: "macroscope-probe", dependencies: ["MacroscopeEngine", "MacroscopeSources", "MacroscopeCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")], swiftSettings: strict),
        .testTarget(name: "MacroscopeCoreTests", dependencies: ["MacroscopeCore"], swiftSettings: strict),
        .testTarget(name: "MacroscopeSourcesTests", dependencies: ["MacroscopeSources"], swiftSettings: strict),
        .testTarget(name: "MacroscopeEngineTests", dependencies: ["MacroscopeEngine"], resources: [.copy("Fixtures")], swiftSettings: strict),
        .testTarget(name: "MacroscopeStoreTests", dependencies: ["MacroscopeStore"], swiftSettings: strict),
        .testTarget(name: "MacroscopeInsightsTests", dependencies: ["MacroscopeInsights"], resources: [.copy("Fixtures")], swiftSettings: strict),
        .testTarget(name: "MacroscopeIPCTests", dependencies: ["MacroscopeIPC"], swiftSettings: strict),
        .testTarget(name: "MacroscopeExplainTests", dependencies: ["MacroscopeExplain"], resources: [.copy("Eval")], swiftSettings: strict),
        .testTarget(name: "MacroscopeMCPTests", dependencies: ["MacroscopeMCP"], swiftSettings: strict),
        .testTarget(name: "MacroscopeLocalAITests", dependencies: ["MacroscopeLocalAI"], swiftSettings: strict),
        .testTarget(name: "MacroscopeAgentKitTests", dependencies: ["MacroscopeAgentKit"], swiftSettings: strict),
        .testTarget(name: "MacroscopeCLIKitTests", dependencies: ["MacroscopeCLIKit"], swiftSettings: strict),
        .testTarget(name: "HardwareTests", dependencies: ["MacroscopeEngine", "MacroscopeSources"], swiftSettings: strict),
    ]
)
