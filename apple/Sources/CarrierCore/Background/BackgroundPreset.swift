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

    /// Each dark preset with the light one of the same hue and feel, read from the colours `scripts/background-presets/index.html` draws them with: dusk's
    /// indigo and magenta against rose's pinks, midnight's blues against lavender's periwinkle, lagoon's teal against mist's pale blue, moss's greens against
    /// mint's, ember's reds and oranges against dawn's, graphite's muted neutral against sand's. It is read both ways (`counterpart`).
    private static let pairs: [(dark: String, light: String)] = [
        ("dusk", "rose"), ("midnight", "lavender"), ("lagoon", "mist"), ("moss", "mint"), ("ember", "dawn"), ("graphite", "sand"),
    ]

    /// The preset of the other tone that goes with this one: what a dark one becomes when the window turns light, and the other way round.
    public var counterpart: BackgroundPreset {
        let id = Self.pairs.first { $0.dark == self.id }?.light ?? Self.pairs.first { $0.light == self.id }?.dark ?? self.id
        return Self.preset(id: id) ?? self
    }

    /// The bundled JPEG; nil when the file is missing from the bundle.
    public var url: URL? { carrierResources.url(forResource: id, withExtension: "jpg", subdirectory: "BackgroundPresets") }
}
