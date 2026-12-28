// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OmegaKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "EmulatorKit", targets: ["EmulatorKit"])],
    targets: [
        .target(name: "CLibretro"),
        // LZMA SDK (public domain) plus a small 7z extractor, see Sources/CLzma/sdk/LICENSE-lzma-sdk.txt.
        .target(name: "CLzma", exclude: ["sdk/LICENSE-lzma-sdk.txt"],
                cSettings: [.define("Z7_PPMD_SUPPORT"), .define("Z7_EXTRACT_ONLY"), .headerSearchPath("sdk")]),
        .target(name: "EmulatorKit", dependencies: ["CLibretro", "CLzma"]),
        .testTarget(name: "EmulatorKitTests", dependencies: ["EmulatorKit"]),
    ]
)
