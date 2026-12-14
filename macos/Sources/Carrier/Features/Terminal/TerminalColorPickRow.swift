import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A colour of Settings › Terminal that follows the theme until the person picks one: a disc that is the theme's own colour (chosen while none is picked)
/// and a disc of every hue that opens the Mac's color panel. Blocks and Colors draw it the same way, so the piece is one.
/// What is stored is `#rrggbb`, or nothing while the colour follows the theme.
struct TerminalColorPickRow: View {
    let id: String
    let title: String
    let detail: String
    @Binding var stored: String?
    /// What following the theme gives, shown on the first disc and as the color the panel opens on.
    let theme: RGBA
    var first = false
    /// Why the colour shows nowhere as things are: it takes the detail's place and the row is dimmed.
    var off: String? = nil
    /// Called when the person picks a colour or goes back to the theme's.
    var touched: () -> Void = {}

    var body: some View {
        SettingsTabRow(id: id, title: title, detail: off ?? detail, first: first) {
            TerminalColorDiscs(stored: $stored, theme: theme).accessibilityElement(children: .contain).accessibilityLabel(title)
                .disabled(off != nil)
        }
        .foregroundStyle(off == nil ? Color.primary : Color.secondary)
        .onChange(of: stored) { touched() }
    }
}

/// The two discs of `TerminalColorPickRow`, with no row around them (the popover of a palette swatch is the other place they are).
struct TerminalColorDiscs: View {
    @Binding var stored: String?
    let theme: RGBA

    var body: some View {
        let color = Binding<RGBA?>(
            get: { stored.flatMap(RGBA.init(hexString:)) },
            set: { stored = $0?.hexString }
        )
        HStack(spacing: Tokens.Space.s8) {
            ColorDisc(Copy.terminalSettingsBlocksFollowTheme(), chosen: color.wrappedValue == nil) {
                Circle().fill(Color(theme)).overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
            } action: { color.wrappedValue = nil }
            ColorDisc(Copy.terminalSettingsBlocksPickColor(), chosen: color.wrappedValue != nil) {
                MulticolorFace(picked: color.wrappedValue.map { Color($0) })
            } action: {
                ColorPanelOpener.shared.open(color: NSColor(Color(color.wrappedValue ?? theme))) { picked in
                    guard let rgb = picked.usingColorSpace(.sRGB) else { return }
                    color.wrappedValue = RGBA(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
                }
            }
        }
    }
}
