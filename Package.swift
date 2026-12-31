// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "dwall",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "dwall"),
        .testTarget(name: "dwallTests", dependencies: ["dwall"])
    ]
)
