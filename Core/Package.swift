// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RuzzhoundCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RuzzhoundCore", targets: ["RuzzhoundCore"])],
    targets: [
        .target(name: "RuzzhoundCore", resources: [.copy("Resources/Lists")]),
        .testTarget(name: "RuzzhoundCoreTests", dependencies: ["RuzzhoundCore"], exclude: ["Examples"]),
    ]
)
