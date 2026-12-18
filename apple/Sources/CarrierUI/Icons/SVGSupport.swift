import Foundation

/// What the iPhone's `SVGImage` reads of an SVG, in one place so the renderer and the test that walks the bundled files (`SVGSupportTests`) cannot disagree.
/// It is not iOS-only: the test runs on both platforms, and the Mac draws SVG with `NSImage`, which reads all of it.
/// A new file that needs more (a gradient, a clip, a transform) needs `SVGImage` taught first, and then it is added here.
enum SVGSupport {
    /// The elements that make a shape or group, and so the ones `SVGImage` reads. It switches over this type, so a case without a branch does not build.
    enum Element: String, CaseIterable {
        case svg, g, path, circle, ellipse, rect, line, polyline, polygon
    }

    /// The elements a file may have that draw nothing, and are left alone.
    static let inertElements: Set<String> = ["title"]

    /// How a shape is painted; `g` and `svg` pass it on to what they hold. It also switches over this type.
    enum Presentation: String, CaseIterable {
        case fill, stroke, fillRule = "fill-rule", fillOpacity = "fill-opacity"
        case strokeWidth = "stroke-width", strokeLinecap = "stroke-linecap", strokeLinejoin = "stroke-linejoin"
    }

    /// The attributes that say where a shape is, per element. The renderer asserts it only reads these.
    static let geometry: [Element: Set<String>] = [
        .svg: ["viewBox"], .g: [], .path: ["d"], .circle: ["cx", "cy", "r"], .ellipse: ["cx", "cy", "rx", "ry"], .rect: ["x", "y", "width", "height", "rx", "ry"],
        .line: ["x1", "y1", "x2", "y2"], .polyline: ["points"], .polygon: ["points"],
    ]

    /// The attributes a file may have that change nothing in what is drawn: the namespace, a class, the size of the box (the `viewBox` is what is read), a CSS
    /// layout hint on `svg`, and the clip rule of a path that has no clip.
    static let inertAttributes: [Element: Set<String>] = [.svg: ["xmlns", "class", "width", "height", "style"], .path: ["clip-rule"]]

    /// The commands of a path's `d`, absolute and relative.
    static let pathCommands: Set<Character> = Set("MLHVCSQAZmlhvcsqaz")

    /// Whether `value` is a paint `SVGImage` reads: a colour is drawn black (the image is a template) and `none` is not drawn, but a reference (`url(#gradient)`) is not.
    static func readsPaint(_ value: String) -> Bool { value.hasPrefix("url(") == false }
}
