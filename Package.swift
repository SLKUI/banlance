// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Banlance",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "BanlanceKit", targets: ["BanlanceKit"]),
        .executable(name: "banlance-probe", targets: ["BanlanceProbe"]),
        .executable(name: "banlanced", targets: ["BanlanceDaemon"]),
        .executable(name: "Banlance", targets: ["BanlanceApp"]),
    ],
    targets: [
        .target(name: "BanlanceKit"),
        .executableTarget(name: "BanlanceProbe", dependencies: ["BanlanceKit"]),
        .executableTarget(name: "BanlanceDaemon", dependencies: ["BanlanceKit"]),
        .executableTarget(name: "BanlanceApp", dependencies: ["BanlanceKit"]),
        .testTarget(name: "BanlanceKitTests", dependencies: ["BanlanceKit"]),
    ]
)
