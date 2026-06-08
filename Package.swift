// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RuntimeRadar",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "RuntimeRadarCore", targets: ["RuntimeRadarCore"]),
        .executable(name: "runtime-radar", targets: ["runtime-radar"]),
        .executable(name: "RuntimeRadarMenu", targets: ["RuntimeRadarMenu"])
    ],
    targets: [
        .target(name: "RuntimeRadarCore"),
        .executableTarget(name: "runtime-radar", dependencies: ["RuntimeRadarCore"]),
        .executableTarget(name: "RuntimeRadarMenu", dependencies: ["RuntimeRadarCore"]),
        .testTarget(name: "RuntimeRadarCoreTests", dependencies: ["RuntimeRadarCore"])
    ]
)
