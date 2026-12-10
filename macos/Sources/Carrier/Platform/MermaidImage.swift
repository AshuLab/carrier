import AppKit
import MermaidRender

/// Mermaid source as an image in the colours of the chat, with its description for VoiceOver; nil when it is not a diagram MermaidKit reads.
/// The library caches what it drew and refuses a source too big to lay out quickly.
/// ponytail: drawn on the main thread (some 25 ms for a dense one); `MermaidRenderer.renderImage` is the async way if a transcript hitches.
func mermaidImage(_ source: String, dark: Bool, accent: NSColor) -> NSImage? {
    // the library's own light or dark, with the app's accent
    let base = DiagramTheme(prefersDark: dark)
    let theme = DiagramTheme(
        ink: base.ink, secondaryTextColor: base.secondaryTextColor, tertiaryTextColor: base.tertiaryTextColor,
        canvas: base.canvas, accent: accent, hairline: base.hairline, prefersDark: dark
    )
    // a copy: the description is ours, the cached image is the library's
    guard let image = MermaidRenderer.image(source: source, theme: theme)?.copy() as? NSImage else { return nil }
    image.accessibilityDescription = MermaidRenderer.altText(source: source)
    return image
}
