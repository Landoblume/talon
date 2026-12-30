// swift-tools-version: 5.9
import PackageDescription

// TalonCore holds the zone and gesture logic with no macOS UI or private frameworks,
// so it is unit tested. CMultitouch declares the private MultitouchSupport calls that
// give raw finger positions from any app.
let package = Package(
    name: "Talon",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TalonCore", targets: ["TalonCore"]),
        .executable(name: "Talon", targets: ["Talon"]),
    ],
    targets: [
        .target(name: "TalonCore"),
        .target(
            name: "CMultitouch",
            linkerSettings: [
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"]),
                .linkedFramework("MultitouchSupport"),
            ]
        ),
        .executableTarget(name: "Talon", dependencies: ["TalonCore", "CMultitouch"]),
        .testTarget(name: "TalonCoreTests", dependencies: ["TalonCore"]),
    ]
)
