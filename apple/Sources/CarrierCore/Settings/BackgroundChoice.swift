import Foundation

/// The two preferences that say what the window's background is, changed together: `appearance.background.image` (the copy in the Carrier folder) and
/// `appearance.background.preset` (the id of the bundled picture that copy came from, nil for the person's own file). A change copies through
/// `BackgroundImageStore` and gives back the new pair, so the caller stores both or neither.
public struct BackgroundChoice: Equatable, Sendable {
    public let image: String?
    public let preset: String?

    public init(image: String?, preset: String?) {
        self.image = image
        self.preset = preset
    }

    /// The preset the grid marks: only while its copy is still the background.
    public var chosenPreset: String? { image == nil ? nil : preset }

    /// Copies the bundled picture of `preset` as a picked file is, and drops the copy that was.
    public func choosing(_ preset: BackgroundPreset, in store: BackgroundImageStore) throws -> BackgroundChoice {
        guard let url = preset.url else {
            // a build that lost its resource: not the person's file, so it is logged here
            NSLog("Carrier: the bundled background %@ is missing", preset.id)
            throw BackgroundImageError.storageFailed("the bundled picture \(preset.id) is missing")
        }
        return BackgroundChoice(image: try store.save(from: url, replacing: image), preset: preset.id)
    }

    /// The preset this background has to become when the window shows `scheme`: its counterpart, when it is a bundled preset whose tone does not suit the
    /// scheme. Nil for the person's own picture, for no picture, for a preset that already suits (so a switch does not repeat), and for an id no preset has.
    public func presetFollowing(_ scheme: ThemeScheme) -> BackgroundPreset? {
        guard let id = chosenPreset, let current = BackgroundPreset.preset(id: id) else { return nil }
        return current.tone == (scheme == .dark ? .dark : .light) ? nil : current.counterpart
    }

    /// Copies the person's own file; whichever preset was chosen no longer is.
    public func choosing(file url: URL, in store: BackgroundImageStore) throws -> BackgroundChoice {
        BackgroundChoice(image: try store.save(from: url, replacing: image), preset: nil)
    }

    public func removing(from store: BackgroundImageStore) -> BackgroundChoice {
        store.delete(image)
        return BackgroundChoice(image: nil, preset: nil)
    }
}

extension BackgroundPreset {
    /// What the person reads for this preset; the id itself for one the copy does not name.
    public func name(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let which: Copy.AppearanceBackgroundPresetName? = switch id {
        case "dusk": .dusk
        case "midnight": .midnight
        case "lagoon": .lagoon
        case "moss": .moss
        case "ember": .ember
        case "graphite": .graphite
        case "mist": .mist
        case "lavender": .lavender
        case "mint": .mint
        case "sand": .sand
        case "rose": .rose
        case "dawn": .dawn
        default: nil
        }
        return which.map { Copy.appearanceBackgroundPresetName(which: $0, bundle: bundle, locale: locale) } ?? id
    }
}
