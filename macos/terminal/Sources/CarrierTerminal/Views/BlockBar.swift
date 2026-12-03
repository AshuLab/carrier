import AppKit
import SwiftUI

/// The controls on a block's header line: Copy Output, Run Again and More (each only when `BlockAction`s offered), and on the pinned command a fold
/// button last. They are drawn in the pane's own text colour, and a short fade under them hides a long header softly instead of cutting it.
struct BlockBar: View {
    let frame: BlockFrame
    let offering: Set<BlockAction>
    let canRerun: Bool
    let strings: BlockActionStrings
    /// 1 on an opaque pane; 0 on a translucent one, where any solid colour would show as a patch.
    let surfaceOpacity: Double
    let ink: RGB
    /// The header's width less what the host's own controls take.
    let width: CGFloat
    let height: CGFloat
    /// Whether the pointer is on the bar: the view reports the pointer gone from the block as soon as the bar is under it.
    let onHover: (Bool) -> Void
    let copyOutput: () -> Void
    let rerun: () -> Void
    let more: () -> Void
    var fold: (() -> Void)?

    var body: some View {
        let surface = Color(rgb: frame.surface).opacity(surfaceOpacity)
        let tint = Color(rgb: ink)
        HStack(spacing: 0) {
            if offering.contains(.copyOutput) { button("square.on.square", strings.copyOutput, action: copyOutput) }
            if offering.contains(.runAgain) { button("arrow.clockwise", strings.runAgain, enabled: canRerun, action: rerun) }
            if offering.isEmpty == false { button("ellipsis", strings.more, action: more) }
            if let fold { button("chevron.up", strings.foldPinnedCommand, action: fold) }
        }
        .buttonStyle(BlockBarButtonStyle(tint: tint, restInk: ink.inkShare(on: frame.surface)))
        .padding(.leading, FixedStyle.blockBarFade)
        .frame(height: height)
        .background(
            LinearGradient(
                stops: [.init(color: surface.opacity(0), location: 0), .init(color: surface, location: 0.2)],
                startPoint: .leading, endPoint: .trailing)
        )
        // only the bar itself takes the pointer; the empty part of the header line is the block's
        .contentShape(Rectangle())
        .onHover(perform: onHover)
        .frame(width: width, height: height, alignment: .trailing)
    }

    private func button(_ symbol: String, _ name: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: FixedStyle.blockBarGlyph, weight: .medium))
                .frame(width: FixedStyle.blockBarButtonSide, height: FixedStyle.blockBarButtonSide)
                .contentShape(Rectangle())
        }
        .disabled(enabled == false)
        .help(name)
        .accessibilityLabel(name)
    }
}

extension BlockBar {
    /// The bar over `frame`'s header line, where `TerminalPane` puts it and a preview does: as tall as its buttons, centred on the header, as wide as the header
    /// less the host's `corner`; nothing when the buttons and their fade do not fit.
    @ViewBuilder
    static func placed(
        frame: BlockFrame, offering: Set<BlockAction>, canRerun: Bool, strings: BlockActionStrings, surfaceOpacity: Double, ink: RGB,
        corner: BlockReservedCorner? = nil, onHover: @escaping (Bool) -> Void = { _ in },
        copyOutput: @escaping () -> Void = {}, rerun: @escaping () -> Void = {}, more: @escaping () -> Void = {}, fold: (() -> Void)? = nil
    ) -> some View {
        let side = FixedStyle.blockBarButtonSide
        let span = BlockControls.barSpan(header: frame.header, rect: frame.rect, buttons: side)
        let inset = BlockControls.barTrailingInset(top: span.top, height: span.height, corner: corner)
        if let width = BlockControls.barWidth(
            header: frame.header.width, inset: inset, buttons: BlockControls.buttonCount(offering: offering, hasFold: fold != nil),
            buttonSide: side, fade: FixedStyle.blockBarFade)
        {
            BlockBar(
                frame: frame, offering: offering, canRerun: canRerun, strings: strings, surfaceOpacity: surfaceOpacity, ink: ink,
                width: width, height: span.height, onHover: onHover, copyOutput: copyOutput, rerun: rerun, more: more, fold: fold
            )
            .offset(x: frame.header.minX, y: span.top)
        }
    }
}

/// Icon buttons that sit back until hovered, each in the same square: a fill of the pane's text colour on hover and a stronger one while pressed.
/// `restInk` is the glyph's share of the text colour at rest (the least that reads at 3:1 on its surface).
struct BlockBarButtonStyle: ButtonStyle {
    let tint: Color
    let restInk: Double

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, tint: tint, restInk: restInk) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        let restInk: Double
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let lit = hovering || configuration.isPressed
            configuration.label
                .foregroundStyle(tint.opacity(isEnabled == false ? FixedStyle.blockBarDisabledInk : lit ? max(FixedStyle.blockBarHoverInk, restInk) : restInk))
                .background(
                    tint.opacity(isEnabled == false ? 0 : configuration.isPressed ? FixedStyle.blockBarPressedFill : hovering ? FixedStyle.blockBarHoverFill : 0),
                    in: RoundedRectangle(cornerRadius: FixedStyle.blockBarButtonRadius))
                .onHover { hovering = $0 }
        }
    }
}

/// An NSMenuItem that runs a closure.
final class BlockMenuItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, enabled: Bool, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(runAction), keyEquivalent: "")
        target = self
        isEnabled = enabled
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("built in code") }

    @objc private func runAction() { run() }
}

extension BlockControls {
    /// The block's menu: `host`'s items if it has any, a separator, then each action of `states` (a separator before Run Again), each running `perform`.
    static func menu(after host: NSMenu?, states: [BlockActionState], strings: BlockActionStrings, perform: @escaping (BlockAction) -> Void) -> NSMenu {
        let menu = host ?? NSMenu()
        if menu.items.isEmpty == false, states.isEmpty == false { menu.addItem(.separator()) }
        for state in states {
            if state.separated { menu.addItem(.separator()) }
            menu.addItem(BlockMenuItem(strings.title(of: state.action), enabled: state.enabled) { perform(state.action) })
        }
        return menu
    }
}
