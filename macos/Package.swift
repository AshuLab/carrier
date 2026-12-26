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
        .package(path: "../apple"),
    ],
    targets: [
        .executableTarget(name: "Carrier", dependencies: [
            .product(name: "CarrierCore", package: "apple"),
            .product(name: "CarrierUI", package: "apple"),
            .product(name: "Sparkle", package: "Sparkle"),
            .product(name: "FluidAudio", package: "FluidAudio"),
            .product(name: "WhisperKit", package: "argmax-oss-swift"),
            .product(name: "TTSKit", package: "argmax-oss-swift"),
            .product(name: "CarrierTerminal", package: "terminal"),
            .product(name: "MermaidRender", package: "MermaidKit"),
        ]),
        .testTarget(name: "CarrierTests", dependencies: ["Carrier", .product(name: "CarrierCore", package: "apple"), .product(name: "CarrierUI", package: "apple")], resources: [.copy("Resources/hola-es.wav"), .copy("Resources/hello-en.wav")]),
    ],
    swiftLanguageModes: [.v5]
)
