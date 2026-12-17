// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacPower",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MacPower"),
        .testTarget(name: "MacPowerTests", dependencies: ["MacPower"])
    ]
)
