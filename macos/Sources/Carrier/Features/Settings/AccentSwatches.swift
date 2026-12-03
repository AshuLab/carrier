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

/// The theme's own accent, a line, the seven colors and a multicolor disc that opens the Mac's color panel, as discs; the chosen one has a ring.
/// The line says the first is the theme's and the others are choices of the person.
struct AccentSwatches: View {
    let theme: Theme
    let scheme: ThemeScheme
    @Binding var accent: AccentColor?

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            swatch(Copy.appearanceAccentName(theme: theme.title()), color: themeSurfaces(theme, scheme: scheme, translucent: false).accent.map(Color.init) ?? .accentColor, chosen: accent == nil) { accent = nil }
            SettingsDivider(vertical: true).frame(height: 18).padding(.horizontal, Tokens.Space.s4)
            ForEach(AccentColor.allCases, id: \.self) { option in
                swatch(option.title(), color: Color(option.color), chosen: accent == option) { accent = option }
            }
            customSwatch
        }
    }

        /// A disc of every hue that opens the Mac's own color panel; once a color is picked, it fills the middle of the disc.
    private var customSwatch: some View {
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

    private func swatch(_ name: String, color: Color, chosen: Bool, choose: @escaping () -> Void) -> some View {
        ColorDisc(name, chosen: chosen, face: { Circle().fill(color) }, action: choose)
    }
}

/// One 18 pt disc that is a button, the chosen one with a ring: the piece of the accent's swatches and of a terminal color that may follow the theme.
struct ColorDisc<Face: View>: View {
    let name: String
    let help: String
    let chosen: Bool
    let face: Face
    let action: () -> Void

    init(_ name: String, help: String? = nil, chosen: Bool, @ViewBuilder face: () -> Face, action: @escaping () -> Void) {
        self.name = name
        self.help = help ?? name
        self.chosen = chosen
        self.face = face()
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            face.frame(width: 18, height: 18)
                .padding(Tokens.Space.s3).overlay(Circle().strokeBorder(chosen ? Color.primary.opacity(0.7) : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain).tooltip(help).accessibilityLabel(name).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The face of a `ColorDisc` that opens the color panel: every hue, and the picked color in the middle once there is one.
struct MulticolorFace: View {
    let picked: Color?

    var body: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
            if let picked { Circle().fill(picked).padding(Tokens.Space.s4) }
        }
    }
}
