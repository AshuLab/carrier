import Foundation

/// One of the twelve factory backgrounds: a JPEG drawn by `scripts/background-presets/` and bundled, so choosing one needs no download and no file of the
/// person's. The names people read for them live in the copy, not here.
public struct BackgroundPreset: Identifiable, Equatable, Sendable {
    /// Whether the picture is dark or light, for the window scheme it suits.
    public enum Tone: Sendable { case dark, light }

    public let id: String
    public let tone: Tone

    /// The six dark ones, then the six light ones.
    public static let all: [BackgroundPreset] =
        ["dusk", "midnight", "lagoon", "moss", "ember", "graphite"].map { BackgroundPreset(id: $0, tone: .dark) }
        + ["mist", "lavender", "mint", "sand", "rose", "dawn"].map { BackgroundPreset(id: $0, tone: .light) }

    public static func preset(id: String) -> BackgroundPreset? { all.first { $0.id == id } }

    /// The bundled JPEG; nil when the file is missing from the bundle.
    public var url: URL? { carrierResources.url(forResource: id, withExtension: "jpg", subdirectory: "BackgroundPresets") }
}
