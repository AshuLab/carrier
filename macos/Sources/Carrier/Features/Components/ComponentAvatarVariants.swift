#if !CARRIER_RELEASE
import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The avatar's page: the scale in both shapes, the fills, the fallback of a photo, the badge and the group.
struct ComponentAvatarVariants: View {
    private static let sizes: [(name: String, size: AvatarSize)] = [(".xs", .xs), (".sm", .sm), (".md", .md), (".lg", .lg), (".xl", .xl)]
    private static let tools = ["claude", "codex", "antigravity", "gemini", "opencode"]
    private static let palette = [ProjectIcon.palette[0], ProjectIcon.palette[7], ProjectIcon.palette[14], ProjectIcon.palette[19]]

    /// A photo that is only a symbol, so the page needs no network.
    private static let photo: NSImage? = NSImage(systemSymbolName: "mountain.2.fill", accessibilityDescription: nil)

    var body: some View {
        ComponentSection("1 · size — .xs | .sm | .md | .lg | .xl") {
            ForEach(Self.sizes, id: \.name) { entry in
                ComponentSample("size: \(entry.name), shape: .tile | .circle") {
                    row {
                        Avatar(initials: sample(.value).prefix(2).uppercased(), color: Self.palette[0], size: entry.size)
                        Avatar(initials: sample(.value).prefix(2).uppercased(), color: Self.palette[0], size: entry.size, shape: .circle)
                    }
                }
            }
        }
        ComponentSection("2 · fill — .neutral | .color | .tone | .soft | .glass | .clear") {
            ComponentSample("fill: .neutral, a mark in the text colour") {
                row {
                    Avatar(size: .lg) { AccountMark(tool: "claude", size: $0) }
                    Avatar(size: .lg, shape: .circle) { AccountMark(tool: "codex", size: $0) }
                    Avatar(size: .lg) { AccountMark(symbol: "bolt.fill", size: $0) }
                }
            }
            ComponentSample("fill: .glass(), a mark in the text colour") {
                row {
                    Avatar(size: .lg, fill: .glass()) { AccountMark(tool: "claude", size: $0) }
                    Avatar(size: .lg, shape: .circle, fill: .glass()) { AccountMark(tool: "codex", size: $0) }
                    Avatar(size: .xl, fill: .glass()) { AccountMark(tool: "antigravity", size: $0) }
                }
            }
            ComponentSample("fill: .glass(color), letters in white") {
                row {
                    ForEach(Array(Self.palette.enumerated()), id: \.offset) { _, color in
                        Avatar(size: .lg, shape: .circle, fill: .glass(color)) { Text(sample(.value).prefix(2).uppercased()).scaledFont($0 * 0.655, weight: .semibold) }
                    }
                }
            }
            ComponentSample("fill: .tone(.accent | .success | .warning | .danger), a mark in its word") {
                row {
                    ForEach(Array([BadgeTone.accent, .success, .warning, .danger].enumerated()), id: \.offset) { _, tone in
                        Avatar(size: .lg, fill: .tone(tone)) { Glyph(.eye, size: $0 * 0.8) }
                    }
                }
            }
            ComponentSample("fill: .soft(color), .clear") {
                row {
                    Avatar(size: .lg, fill: .soft(.orange, opacity: 0.2)) { Glyph(.terminal, size: $0).foregroundStyle(.orange) }
                    Avatar(size: .lg, fill: .clear) { Glyph(.terminal, size: $0) }
                }
            }
            ComponentSample("fill: .color(palette)") {
                row { ForEach(Array(Self.palette.enumerated()), id: \.offset) { _, color in Avatar(initials: "AB", color: color, size: .lg) } }
            }
        }
        ComponentSection("3 · the face — photo, else mark, else letters") {
            ComponentSample("initials only") { row { Avatar(initials: "SP", color: Self.palette[1], size: .lg) } }
            ComponentSample("initials, mark") { row { Avatar(initials: "SP", color: Self.palette[1], mark: .terminal, size: .lg) } }
            ComponentSample("initials, mark, image") { row { Avatar(initials: "SP", color: Self.palette[1], image: Self.photo, mark: .terminal, size: .lg) } }
            ComponentSample("three letters") { row { Avatar(initials: "ABC", color: Self.palette[2], size: .lg) } }
        }
        ComponentSection("4 · badge — .dot | .disc") {
            ComponentSample("badge: .dot(.green)") { row { Avatar(initials: "SV", color: Self.palette[3], size: .lg, badge: .dot(.green)) } }
            ComponentSample("badge: .dot(.orange), circle") { row { Avatar(initials: "SV", color: Self.palette[3], size: .lg, shape: .circle, badge: .dot(.orange)) } }
            ComponentSample("badge: .disc { an account's mark }") {
                row { Avatar(initials: "RV", color: Self.palette[0], size: .lg, badge: .disc { AccountMark(tool: "claude", size: $0) }) }
            }
            ComponentSample("badge: .disc, at .xl") {
                row { Avatar(initials: "RV", color: Self.palette[0], size: .xl, badge: .disc { AccountMark(tool: "codex", size: $0) }) }
            }
        }
        ComponentSection("5 · AvatarGroup — max, the +n, shape and size; the pointer spreads them and brings in the hidden ones") {
            ComponentSample("3 of 3, .sm") { row { group(count: 3, max: 3, size: .sm) } }
            ComponentSample("max 3 of 5, .sm: the +2") { row { group(count: 5, max: 3, size: .sm) } }
            ComponentSample("max 3 of 4: the fourth is drawn, not counted") { row { group(count: 4, max: 3, size: .sm) } }
            ComponentSample("fill: .glass(), .md") {
                row {
                    AvatarGroup(Array(Self.tools.prefix(5)), id: \.self, max: 3, size: .md, label: "", fill: .glass()) { tool in
                        Avatar(size: .md, fill: .glass()) { AccountMark(tool: tool, size: $0) }
                    }
                }
            }
            ComponentSample("circle, .md") { row { group(count: 5, max: 3, size: .md, shape: .circle) } }
            ComponentSample("size: .xs, as in a sidebar row") { row { group(count: 5, max: 3, size: .xs) } }
            ComponentSample("expandsOnHover: false") { row { group(count: 5, max: 3, size: .sm, expands: false) } }
            ComponentSample("over a selected row") {
                row { group(count: 5, max: 3, size: .sm) }.background(Color.accentColor.opacity(0.6))
            }
        }
    }

    private func group(count: Int, max: Int, size: AvatarSize, shape: AvatarShape = .tile, expands: Bool = true) -> some View {
        AvatarGroup(Array(Self.tools.prefix(count)), id: \.self, max: max, size: size, shape: shape, label: Self.tools.prefix(count).joined(separator: ", "), expandsOnHover: expands) { tool in
            Avatar(size: size, shape: shape) { AccountMark(tool: tool, size: $0) }
        }
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: Tokens.Space.s12) { content() }.padding(Tokens.Space.s10)
    }
}
#endif
