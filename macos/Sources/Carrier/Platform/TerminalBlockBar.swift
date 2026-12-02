import AppKit
import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// The controls on a block's header line, drawn by the app over the package's hover: Copy Output, Run Again and More, and on the pinned command a fold
/// button last. A short fade under it hides a long header softly instead of cutting it.
struct TerminalBlockBar: View {
    let frame: BlockFrame
    let canRerun: Bool
    /// 1 on an opaque pane; 0 on a translucent one, where any solid colour would show as a patch.
    let surfaceOpacity: Double
    let ink: RGB
    /// The buttons' side, and so the bar's least height.
    static let buttonSide: CGFloat = 24
    /// The fade's length before the first button.
    static let fade = Tokens.Space.s16
    /// The header's width less what the pane's own controls take.
    let width: CGFloat
    let height: CGFloat
    /// Whether the pointer is on the bar: the package reports the pointer gone from the block as soon as the bar is under it.
    let onHover: (Bool) -> Void
    let copyOutput: () -> Void
    let rerun: () -> Void
    let more: () -> Void
    var fold: (() -> Void)?

    var body: some View {
        let surface = Color(rgb: frame.surface).opacity(surfaceOpacity)
        HStack(spacing: Tokens.Space.none) {
            IconButton(icon: .copy, name: Copy.terminalBlockCopyOutput(), action: copyOutput)
            IconButton(icon: .refresh, name: Copy.terminalBlockRunAgain(), enabled: canRerun, action: rerun)
            IconButton(icon: .dots, name: Copy.terminalBlockMore(), action: more)
            if let fold { IconButton(icon: .chevronUp, name: Copy.terminalBlockFold(), action: fold) }
        }
        .foregroundStyle(Color(rgb: ink))
        // the pane's colours, not the app's: the hover fill of the buttons follows the text
        .environment(\.colorScheme, Self.isLight(ink) ? .dark : .light)
        .padding(.leading, Self.fade)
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

    /// Whether a text colour is light (so the pane is dark).
    static func isLight(_ rgb: RGB) -> Bool {
        (0.299 * Double(rgb.r) + 0.587 * Double(rgb.g) + 0.114 * Double(rgb.b)) / 255 > 0.5
    }
}

/// An NSMenuItem that runs a closure.
final class TerminalBlockMenuItem: NSMenuItem {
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
