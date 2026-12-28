// swift-tools-version:6.0
import PackageDescription

// Builds with Command Line Tools only: `swift build --build-system native` (see Makefile).
let package = Package(
    name: "Doppio",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Doppio", targets: ["Doppio"]),
        .executable(name: "doppiod", targets: ["doppiod"]),
    ],
    targets: [
        .target(
            name: "DoppioCore",
            path: "Sources/DoppioCore",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        // What the status menu shows and says, as pure functions of the helper's state, and the commands
        // (`Doppio sleep`); no AppKit.
        .target(name: "DoppioMenu", dependencies: ["DoppioCore"], path: "Sources/DoppioMenu"),
        .executableTarget(name: "Doppio", dependencies: ["DoppioCore", "DoppioMenu"], path: "Sources/Doppio"),
        .executableTarget(name: "doppiod", dependencies: ["DoppioCore"], path: "Sources/doppiod"),
        .testTarget(name: "DoppioCoreTests", dependencies: ["DoppioCore"], path: "Tests/DoppioCoreTests"),
        .testTarget(name: "DoppioMenuTests", dependencies: ["DoppioMenu", "DoppioCore"], path: "Tests/DoppioMenuTests"),
    ],
    swiftLanguageModes: [.v5]
)
