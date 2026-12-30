// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PulltideKit",
    platforms: [.macOS(.v15)],
    products: [.library(name: "PulltideKit", targets: ["PulltideKit"])],
    targets: [
        .target(name: "PulltideKit"),
        .testTarget(name: "PulltideKitTests", dependencies: ["PulltideKit"]),
    ]
)
