import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

extension ProjectColor {
    /// The step of the hue a group's name and glyph are drawn in: the same as `color` in light, a lighter one in dark, where `color` is too dim on the sidebar.
    var textColor: Color {
        switch self {
        case .red: Color(Tokens.ProjectColorText.red)
        case .orange: Color(Tokens.ProjectColorText.orange)
        case .yellow: Color(Tokens.ProjectColorText.yellow)
        case .green: Color(Tokens.ProjectColorText.green)
        case .teal: Color(Tokens.ProjectColorText.teal)
        case .blue: Color(Tokens.ProjectColorText.blue)
        case .purple: Color(Tokens.ProjectColorText.purple)
        case .pink: Color(Tokens.ProjectColorText.pink)
        }
    }

    /// The bright step of each hue for the colour pickers' swatches and cells, where `color` (made for white initials) reads dim.
    var swatch: Color {
        switch self {
        case .red: Color(Tokens.ProjectColorSwatch.red)
        case .orange: Color(Tokens.ProjectColorSwatch.orange)
        case .yellow: Color(Tokens.ProjectColorSwatch.yellow)
        case .green: Color(Tokens.ProjectColorSwatch.green)
        case .teal: Color(Tokens.ProjectColorSwatch.teal)
        case .blue: Color(Tokens.ProjectColorSwatch.blue)
        case .purple: Color(Tokens.ProjectColorSwatch.purple)
        case .pink: Color(Tokens.ProjectColorSwatch.pink)
        }
    }

    /// Muted hues chosen to match `ProjectIcon.palette` so white initials and marks keep readable contrast in both light and dark appearances.
    var color: Color {
        switch self {
        case .red: Color(Tokens.ProjectColor.red)
        case .orange: Color(Tokens.ProjectColor.orange)
        case .yellow: Color(Tokens.ProjectColor.yellow)
        case .green: Color(Tokens.ProjectColor.green)
        case .teal: Color(Tokens.ProjectColor.teal)
        case .blue: Color(Tokens.ProjectColor.blue)
        case .purple: Color(Tokens.ProjectColor.purple)
        case .pink: Color(Tokens.ProjectColor.pink)
        }
    }
}

extension HostColor {
    /// The three steps of the hue in `design/tokens.json`: the muted tint of a header or a box, the bright swatch of a picker and the text step of a glyph over the tint.
    private var steps: (tint: SchemePair<UInt32>, swatch: SchemePair<UInt32>, text: SchemePair<UInt32>) {
        switch self {
        case .red: (Tokens.ProjectColor.red, Tokens.ProjectColorSwatch.red, Tokens.ProjectColorText.red)
        case .orange: (Tokens.ProjectColor.orange, Tokens.ProjectColorSwatch.orange, Tokens.ProjectColorText.orange)
        case .yellow: (Tokens.ProjectColor.yellow, Tokens.ProjectColorSwatch.yellow, Tokens.ProjectColorText.yellow)
        case .lime: (Tokens.ProjectColor.lime, Tokens.ProjectColorSwatch.lime, Tokens.ProjectColorText.lime)
        case .green: (Tokens.ProjectColor.green, Tokens.ProjectColorSwatch.green, Tokens.ProjectColorText.green)
        case .teal: (Tokens.ProjectColor.teal, Tokens.ProjectColorSwatch.teal, Tokens.ProjectColorText.teal)
        case .blue: (Tokens.ProjectColor.blue, Tokens.ProjectColorSwatch.blue, Tokens.ProjectColorText.blue)
        case .purple: (Tokens.ProjectColor.purple, Tokens.ProjectColorSwatch.purple, Tokens.ProjectColorText.purple)
        case .fuchsia: (Tokens.ProjectColor.fuchsia, Tokens.ProjectColorSwatch.fuchsia, Tokens.ProjectColorText.fuchsia)
        case .pink: (Tokens.ProjectColor.pink, Tokens.ProjectColorSwatch.pink, Tokens.ProjectColorText.pink)
        case .mint: (Tokens.ProjectColor.mint, Tokens.ProjectColorSwatch.mint, Tokens.ProjectColorText.mint)
        case .cyan: (Tokens.ProjectColor.cyan, Tokens.ProjectColorSwatch.cyan, Tokens.ProjectColorText.cyan)
        case .indigo: (Tokens.ProjectColor.indigo, Tokens.ProjectColorSwatch.indigo, Tokens.ProjectColorText.indigo)
        case .brown: (Tokens.ProjectColor.brown, Tokens.ProjectColorSwatch.brown, Tokens.ProjectColorText.brown)
        case .gray: (Tokens.ProjectColor.gray, Tokens.ProjectColorSwatch.gray, Tokens.ProjectColorText.gray)
        }
    }

    /// What a host's header and box are tinted with: the muted hue a project's tile has. Not `color`, which is the system's own and is what an account's mark uses.
    var tint: Color { Color(steps.tint) }
    /// The bright step for the picker's swatches and mark cells.
    var swatch: Color { Color(steps.swatch) }
    /// The step a host's glyph is drawn in over its tint.
    var textColor: Color { Color(steps.text) }
}

/// Loads and caches the PNGs of the terminal list's icons from `terminal-icons`, and draws the pictures a host keeps for project icons, returning nil when there is none or it is unreadable so the tile falls back to color and mark.
@MainActor enum ProjectIconImageCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(named fileName: String?, in store: ProjectIconStore) -> NSImage? {
        guard let url = store.existingURL(for: fileName) else {
            if let stale = store.fileURL(for: fileName) { cache.removeObject(forKey: stale.path as NSString) }
            return nil
        }
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let loaded = NSImage(contentsOf: url), loaded.isValid, loaded.size.width > 0, loaded.size.height > 0 else { return nil }
        cache.setObject(loaded, forKey: key)
        return loaded
    }

    /// The picture a project's host keeps for `ref`, drawn from the bytes `images` asked it for: nil until they are here, and when they are not an image. Kept by host (its `images`), project and image name.
    static func image(for ref: ProjectIconImageRef, in images: ProjectIconImages) -> NSImage? {
        guard let data = images.data(for: ref) else { return nil }
        let key = "\(ObjectIdentifier(images).hashValue)|\(ref.path)|\(ref.name)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let loaded = NSImage(data: data), loaded.isValid, loaded.size.width > 0, loaded.size.height > 0 else { return nil }
        cache.setObject(loaded, forKey: key)
        return loaded
    }
}

extension ProjectIcon {
    /// The icon of a project's tile: its color (a chosen one, else the palette's at the tile's index), its mark or initials, and its picture from `images` (the pictures of the host the tile's project is on;
    /// This Mac's when not given).
    @MainActor init(tile: ProjectTile, images: ProjectIconImages? = nil, working: Bool = false, background: Bool = false, finished: Bool = false, side: CGFloat? = nil) {
        let color: Color
        switch tile.color {
        case .named(let named): color = named.color
        case .hashed(let index): color = Self.palette[index % Self.palette.count]
        }
        let images = images ?? ProjectsModel.thisMac.iconImages
        let content: (initials: String, mark: AppIcon?) =
            switch tile.content {
            case .initials(let letters): (letters, nil)
            case .mark(let icon): ("", icon)
            }
        self.init(
            initials: content.initials, color: color, mark: content.mark, image: tile.image.flatMap { ProjectIconImageCache.image(for: $0, in: images) },
            working: working, background: background, finished: finished, side: side ?? ProjectIcon.size
        )
    }

    /// The icon of the project whose folder is `base` on the host `host`: what the person set on it in that host's projects, else made from `name` and `colorKey` as it was before projects.
    /// A `scratch` session is no project: its tile is the dashed scratch one, whatever its folder is.
    @MainActor init(base: String, host: String, name: String, colorKey: String, working: Bool = false, background: Bool = false, finished: Bool = false, scratch: Bool = false) {
        if scratch {
            self.init(initials: "", color: Self.scratchColor, working: working, background: background, finished: finished, scratch: true)
            return
        }
        let projects = ProjectsHostsModel.shared
        let tile = projectTile(path: base, in: projects.rows(ofHost: host), fallback: projectTile(name: name, colorKey: colorKey))
        self.init(tile: tile, images: projects.existing(forHost: host)?.iconImages, working: working, background: background, finished: finished)
    }

    /// The icon of an epic's repository `owner/name`: its project's when one has it as its `origin`, else made from `name` and `colorKey` as it was before projects. Epics are This Mac's engine's, so the projects are This Mac's.
    @MainActor init(repo: String, name: String, colorKey: String, working: Bool = false) {
        self.init(tile: projectTile(repo: repo, in: ProjectsModel.thisMac.rows, fallback: projectTile(name: name, colorKey: colorKey)), working: working)
    }
}
