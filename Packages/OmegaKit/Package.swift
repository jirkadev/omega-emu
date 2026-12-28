// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OmegaKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "EmulatorKit", targets: ["EmulatorKit"])],
    targets: [
        .target(name: "CLibretro"),
        .target(name: "EmulatorKit", dependencies: ["CLibretro"]),
        .testTarget(name: "EmulatorKitTests", dependencies: ["EmulatorKit"]),
    ]
)
