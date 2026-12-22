import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Opens the Mac's color panel and tells what the person picks in it, until another place opens it.
@MainActor final class ColorPanelOpener: NSObject {
    static let shared = ColorPanelOpener()
    private var picked: ((NSColor) -> Void)?

    func open(color: NSColor, picked: @escaping (NSColor) -> Void) {
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isFloatingPanel = true
        // the old row forgotten first: the panel still points at it, and showing the new color would send it that color as a pick
        self.picked = nil
        panel.color = color
        self.picked = picked
        panel.setTarget(self)
        panel.setAction(#selector(changed(_:)))
        NSApp.activate()
        if panel.isVisible == false { place(panel, besides: NSEvent.mouseLocation) }
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    @objc private func changed(_ panel: NSColorPanel) { picked?(panel.color) }

    /// The panel has no place of its own the first time: next to the click, on the side with room, so the page it changes stays in sight.
    private func place(_ panel: NSColorPanel, besides point: NSPoint) {
        let room = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let size = panel.frame.size
        var x = point.x + 24
        if x + size.width > room.maxX { x = point.x - size.width - 24 }
        let y = min(max(point.y - size.height / 2, room.minY), room.maxY - size.height)
        panel.setFrameOrigin(NSPoint(x: max(x, room.minX), y: y))
    }
}

extension AccentSwatches where Custom == CustomAccentDisc {
    /// The accent's swatches as the Mac draws them: the last disc opens the color panel.
    init(theme: Theme, scheme: ThemeScheme, accent: Binding<AccentColor?>) {
        self.init(theme: theme, scheme: scheme, accent: accent) { CustomAccentDisc(accent: accent) }
    }
}

/// The Mac's disc for any color, the last of the accent's swatches: every hue, which opens the color panel; once a color is picked, it fills the middle.
struct CustomAccentDisc: View {
    @Binding var accent: AccentColor?

    var body: some View {
        let chosen = accent?.isCustom == true
        return ColorDisc(Copy.appearanceCustomAccent(), help: Copy.appearanceCustomColor(), chosen: chosen) {
            MulticolorFace(picked: accent.flatMap { chosen ? Color($0.color) : nil })
        } action: {
            ColorPanelOpener.shared.open(color: accent.map { NSColor(Color($0.color)) } ?? .controlAccentColor) { picked in
                guard let rgb = picked.usingColorSpace(.sRGB) else { return }
                accent = .own(RGBA(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent))
            }
        }
    }
}
