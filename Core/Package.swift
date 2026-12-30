// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RoosterCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "RoosterCore"),
        .testTarget(name: "RoosterCoreTests", dependencies: ["RoosterCore"]),
    ]
)
