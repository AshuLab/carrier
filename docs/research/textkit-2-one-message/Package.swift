// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "SpikeTextKit2",
    platforms: [.macOS(.v26)],
    targets: [.executableTarget(name: "SpikeTextKit2", path: "Sources")],
    swiftLanguageModes: [.v5]
)
