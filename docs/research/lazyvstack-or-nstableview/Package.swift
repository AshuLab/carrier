// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "SpikeList",
    platforms: [.macOS(.v26)],
    targets: [.executableTarget(name: "SpikeList", path: "Sources")],
    swiftLanguageModes: [.v5]
)
