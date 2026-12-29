// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "tir",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "TirCore", targets: ["TirCore"]),
        .executable(name: "tir", targets: ["tir"]),
        .executable(name: "tir-dev", targets: ["tir-dev"]),
    ],
    targets: [
        .target(name: "TirCore"),
        .target(name: "TirNeural", dependencies: ["TirCore"]),
        .executableTarget(name: "tir", dependencies: ["TirCore", "TirNeural"]),
        .executableTarget(name: "tir-assist", dependencies: ["TirCore"]),
        .executableTarget(name: "tir-dev", dependencies: ["TirCore", "TirNeural"]),
        .testTarget(name: "TirCoreTests", dependencies: ["TirCore", "TirNeural"]),
        .testTarget(name: "TirAppTests", dependencies: ["tir", "TirCore", "TirNeural"]),
    ]
)
