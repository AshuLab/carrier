// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Carrier",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
        .package(url: "https://github.com/FluidInference/FluidAudio", exact: "0.18.3"),
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift", exact: "1.1.1"),
        .package(url: "https://github.com/2389-research/MermaidKit", exact: "2.12.1"),
        .package(path: "terminal"),
    ],
    targets: [
        .target(name: "CarrierCore", resources: [.copy("Resources/FileIcons"), .copy("Resources/CatppuccinIcons"), .copy("Resources/SymbolsIcons"), .copy("Resources/CharmedIcons"), .copy("Resources/ProviderIcons"), .copy("Resources/TablerIcons"), .copy("Resources/LucideIcons"), .copy("Resources/Brand"), .copy("Resources/BackgroundPresets"), .process("Resources/Localizable.xcstrings")]),
        .target(name: "CarrierUI", dependencies: ["CarrierCore"], exclude: ["COMPONENTS.md"]),
        .executableTarget(name: "Carrier", dependencies: [
            "CarrierCore",
            "CarrierUI",
            .product(name: "Sparkle", package: "Sparkle"),
            .product(name: "FluidAudio", package: "FluidAudio"),
            .product(name: "WhisperKit", package: "argmax-oss-swift"),
            .product(name: "CarrierTerminal", package: "terminal"),
            .product(name: "MermaidRender", package: "MermaidKit"),
        ]),
        .testTarget(name: "CarrierCoreTests", dependencies: ["CarrierCore"]),
        .testTarget(name: "CarrierTests", dependencies: ["Carrier", "CarrierUI"], resources: [.copy("Resources/hola-es.wav"), .copy("Resources/hello-en.wav")]),
    ],
    swiftLanguageModes: [.v5]
)
