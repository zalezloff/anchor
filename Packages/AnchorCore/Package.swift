// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AnchorCore",
    platforms: [.iOS("18.0"), .macOS("14.0")],
    products: [
        .library(name: "AnchorCore", targets: ["AnchorCore"]),
    ],
    targets: [
        .target(name: "AnchorCore"),
        .testTarget(name: "AnchorCoreTests", dependencies: ["AnchorCore"]),
    ]
)
