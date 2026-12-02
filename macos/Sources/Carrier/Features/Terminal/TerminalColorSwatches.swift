import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A colour a terminal setting may leave to the theme: a first disc that is what the theme gives (chosen while nothing was picked, and the way back to it) and a multicolour
/// disc that opens the Mac's color panel, the same two discs and ring as `AccentSwatches`. Once a color is picked it fills the middle of the second disc.
struct TerminalColorSwatches: View {
    /// What following the theme looks like, drawn in the first disc.
    let themeColor: RGBA
    /// The row's own name, for VoiceOver.
    let name: String
    @Binding var color: RGBA?

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            disc(Copy.terminalSettingsBlocksFollowTheme(), chosen: color == nil) {
                Circle().fill(Color(themeColor)).overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
            } action: { color = nil }
            disc(Copy.terminalSettingsBlocksPickColor(), chosen: color != nil) {
                ZStack {
                    Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    if let color { Circle().fill(Color(color)).padding(Tokens.Space.s4) }
                }
            } action: {
                ColorPanelOpener.shared.open(color: NSColor(Color(color ?? themeColor))) { picked in
                    guard let rgb = picked.usingColorSpace(.sRGB) else { return }
                    color = RGBA(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    private func disc<Face: View>(_ label: String, chosen: Bool, @ViewBuilder face: () -> Face, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            face().frame(width: 18, height: 18)
                .padding(Tokens.Space.s3).overlay(Circle().strokeBorder(chosen ? Color.primary.opacity(0.7) : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
