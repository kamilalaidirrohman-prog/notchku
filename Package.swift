// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "NotchKu",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "NotchKu", path: "Sources/NotchKu"),
        .testTarget(name: "NotchKuTests", dependencies: ["NotchKu"], path: "Tests/NotchKuTests"),
    ]
)
