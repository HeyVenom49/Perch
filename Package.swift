// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "PerchCore"),
        .target(name: "PerchUI", dependencies: ["PerchCore"]),
        .executableTarget(name: "PerchSnapshots", dependencies: ["PerchUI", "PerchCore"]),
        .executableTarget(
            name: "Perch",
            dependencies: ["PerchCore", "PerchUI"],
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AVFoundation"),
            ]
        ),
        .executableTarget(name: "PerchChecks", dependencies: ["PerchCore", "PerchUI"]),
    ],
    swiftLanguageModes: [.v6]
)
