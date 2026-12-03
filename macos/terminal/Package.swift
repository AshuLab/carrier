// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "CarrierTerminal",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "CarrierTerminal", targets: ["CarrierTerminal"]),
        .executable(name: "TerminalLab", targets: ["TerminalLab"]),
    ],
    targets: [
        // Run ./fetch-vt.sh first: it downloads libghostty-vt 1.0.2 and checks its sha256.
        .binaryTarget(name: "GhosttyVt", path: "Vendor/ghostty-vt.xcframework"),
        .target(name: "CPty"),
        .target(name: "CarrierTerminal", dependencies: ["GhosttyVt", "CPty"]),
        .executableTarget(name: "TerminalLab", dependencies: ["CarrierTerminal"]),
        .testTarget(name: "CarrierTerminalTests", dependencies: ["CarrierTerminal"]),
    ],
    // The same language mode as macos/Package.swift: tools 6.2, Swift 5 mode.
    swiftLanguageModes: [.v5]
)
