import AppKit
import CarrierCore
import MermaidRender

/// Mermaid source as an image in the colours of the chat, with its description for VoiceOver; nil when it is not a diagram MermaidKit reads, or too big
/// to lay out at once (`isDrawableDiagram`). The library caches most of what it drew.
/// ponytail: drawn on the main thread, and a failure or a very large image is not cached; `MermaidRenderer.renderImage` is the async way if a transcript hitches.
func mermaidImage(_ source: String, dark: Bool, accent: NSColor) -> NSImage? {
    guard isDrawableDiagram(source) else { return nil }
    // the library's own light or dark, with the app's accent; its quieter words and its lines are too faint to read on a chat, so they are its ink with less of it
    let base = DiagramTheme(prefersDark: dark)
    let theme = DiagramTheme(
        ink: base.ink, secondaryTextColor: base.ink.withAlphaComponent(0.85), tertiaryTextColor: base.ink.withAlphaComponent(0.7),
        canvas: base.canvas, accent: accent, hairline: base.ink.withAlphaComponent(0.45), prefersDark: dark
    )
    return MermaidRenderer.image(source: source, theme: theme)
}
