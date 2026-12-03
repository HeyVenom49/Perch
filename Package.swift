// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "PerchCore"),
        .executableTarget(
            name: "Perch",
            dependencies: ["PerchCore"],
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AVFoundation"),
            ]
        ),
        .executableTarget(name: "PerchChecks", dependencies: ["PerchCore"]),
    ],
    swiftLanguageModes: [.v6]
)
