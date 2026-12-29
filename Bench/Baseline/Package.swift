// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Baseline",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(name: "tir", path: "../.."),
        .package(
            url: "https://github.com/azooKey/AzooKeyKanaKanjiConverter",
            revision: "6da817432df43103904332a237a424a1ff015d14",
            traits: ["ZenzaiCPU"]
        ),
    ],
    targets: [
        .executableTarget(
            name: "Baseline",
            dependencies: [
                .product(name: "TirCore", package: "tir"),
                .product(name: "KanaKanjiConverterModuleWithDefaultDictionary", package: "AzooKeyKanaKanjiConverter"),
            ],
            swiftSettings: [.interoperabilityMode(.Cxx)]
        )
    ]
)
