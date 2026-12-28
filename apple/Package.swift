// swift-tools-version:6.2
// iOS 27 is written as a string: `.iOS(.v27)` needs tools 6.4, and CI builds with an older toolchain.
import PackageDescription

let package = Package(
    name: "Apple",
    defaultLocalization: "en",
    platforms: [.macOS(.v26), .iOS("27.0")],
    products: [
        .library(name: "CarrierCore", targets: ["CarrierCore"]),
        .library(name: "CarrierUI", targets: ["CarrierUI"]),
        // both in one framework, for the iPhone app and its share sheet to have one copy between them
        .library(name: "CarrierKit", type: .dynamic, targets: ["CarrierCore", "CarrierUI"]),
    ],
    targets: [
        .target(name: "CarrierCore", resources: [.copy("Resources/FileIcons"), .copy("Resources/CatppuccinIcons"), .copy("Resources/SymbolsIcons"), .copy("Resources/CharmedIcons"), .copy("Resources/ProviderIcons"), .copy("Resources/TablerIcons"), .copy("Resources/LucideIcons"), .copy("Resources/Brand"), .copy("Resources/BackgroundPresets"), .copy("Resources/agent-installs.json"), .process("Resources/Localizable.xcstrings")]),
        .target(name: "CarrierUI", dependencies: ["CarrierCore"], exclude: ["COMPONENTS.md"]),
        .testTarget(name: "CarrierCoreTests", dependencies: ["CarrierCore"]),
        .testTarget(name: "CarrierUITests", dependencies: ["CarrierUI", "CarrierCore"]),
    ],
    swiftLanguageModes: [.v5]
)
