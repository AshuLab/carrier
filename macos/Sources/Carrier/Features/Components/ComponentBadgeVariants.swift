#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The badge's page: every tone in each style, then the icon, the dot and the arrow, the two sizes, a colour that is data, the styles of a row and content of its own.
struct ComponentBadgeVariants: View {
    var body: some View {
        ComponentSection("1 · tone — .neutral | .accent | .success | .warning | .danger | .info | .merged") {
            ForEach(Array(BadgeTone.named.enumerated()), id: \.offset) { _, tone in
                ComponentSample("Badge(text, tone: \(name(tone)))", width: componentColumn) { row { Badge(sample(.value), tone: tone) } }
            }
        }
        ComponentSection("2 · style — .soft | .outline | .solid") {
            ForEach(Array(BadgeTone.named.enumerated()), id: \.offset) { _, tone in
                ComponentSample("Badge(text, tone: \(name(tone)), style: .outline | .solid)") {
                    row { Badge(sample(.value), tone: tone, style: .outline); Badge(sample(.value), tone: tone, style: .solid) }
                }
            }
        }
        ComponentSection("3 · icon, dot, trailingIcon") {
            ComponentSample("icon: .checkCircle") { row { Badge(sample(.value), tone: .success, icon: .checkCircle) } }
            ComponentSample("icon: .warningFilled") { row { Badge(sample(.value), tone: .warning, icon: .warningFilled) } }
            ComponentSample("dot: true") { row { Badge(sample(.value), tone: .info, dot: true) } }
            ComponentSample("trailingIcon: .arrowUpRight") { row { Badge(sample(.value), tone: .accent, trailingIcon: .arrowUpRight) } }
        }
        ComponentSection("4 · size — .regular | .small") {
            ComponentSample("size: .regular") { row { Badge(sample(.value), tone: .success, icon: .checkCircle) } }
            ComponentSample("size: .small") { row { Badge(sample(.value), tone: .success, icon: .checkCircle, size: .small) } }
            ComponentSample("a count") { row { Badge("12", size: .small); Badge("3/5") } }
            ComponentSample("long text, in a narrow room", width: 120) { row { Badge(sample(.detail), tone: .warning) }.frame(width: 120, alignment: .leading) }
        }
        ComponentSection("5 · .color(RGBA) — a colour that is data; the word is lifted until it reads") {
            ForEach([0xffff00, 0xffffff, 0x000000, 0xff2d55, 0x30d158, 0x5e5ce6], id: \.self) { hex in
                ComponentSample("tone: .color(0x\(String(hex, radix: 16)))") {
                    row { Badge(sample(.value), tone: .color(RGBA(hex: UInt32(hex)))); Badge(sample(.value), tone: .color(RGBA(hex: UInt32(hex))), style: .outline) }
                }
            }
        }
        ComponentSection("6 · .subtle | .ghost — they follow the row they are in (`rowState`)") {
            ForEach([RowState.resting, .hovered, .selected], id: \.self) { state in
                ComponentSample("style: .subtle | .ghost, rowState: .\(String(describing: state))") {
                    row { Badge("12", style: .subtle, size: .small); Badge(sample(.value), style: .ghost) }
                        .background(state == .selected ? Color.accentColor.opacity(0.6) : .clear).environment(\.rowState, state)
                }
            }
        }
        ComponentSection("7 · Badge(tone:) { content } — content of its own, with the same fill and size") {
            ComponentSample("a word and a button") { row { Badge { HStack(spacing: Tokens.Space.s5) { Text(sample(.value)); Glyph(.close, size: 8) } } } }
            ComponentSample("code font") { row { Badge { Label(sample(.value), icon: .gitBranch).codeFont(11.5) } } }
            ComponentSample("tone with content") { row { Badge(tone: .info) { HStack(spacing: Tokens.Space.s4) { Glyph(.robot, size: 9.5); Text(sample(.value)).fontWeight(.semibold) } } } }
        }
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: Tokens.Space.s10) { content() }.padding(Tokens.Space.s10)
    }

    private func name(_ tone: BadgeTone) -> String { "." + "\(tone)" }
}
#endif
