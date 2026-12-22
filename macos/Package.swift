// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "novrin-toolbox",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../novrin-kit")],
    targets: [
        .target(name: "ClipCore", dependencies: [.product(name: "NovrinKit", package: "novrin-kit")]),
        .executableTarget(name: "NovrinToolbox", dependencies: [
            "ClipCore", .product(name: "NovrinKit", package: "novrin-kit"), .product(name: "NovrinUI", package: "novrin-kit"),
        ]),
        .testTarget(name: "ClipCoreTests", dependencies: ["ClipCore"]),
    ],
    swiftLanguageModes: [.v6]
)
