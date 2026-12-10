// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ReadDeepCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v14),
    ],
    products: [
        .library(name: "ReadDeepCore", targets: ["ReadDeepCore"]),
    ],
    targets: [
        .target(
            name: "ReadDeepCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "ReadDeepCoreTests",
            dependencies: ["ReadDeepCore"]
        ),
        .testTarget(
            name: "ReadDeepCoreBackendTests",
            dependencies: ["ReadDeepCore"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
