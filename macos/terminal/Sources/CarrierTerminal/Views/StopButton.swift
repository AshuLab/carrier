import SwiftUI

/// Stop, for the host's command line: while a command runs it sends Ctrl+C (`session.interrupt()`), and it shows nothing otherwise, so a quick
/// command never flickers through it (`blocks.runningRevealDelay`). Off with `input.showStop`. Put it in the row of `ContextChipsView`.
public struct StopButton: View {
    public let session: TerminalSession
    public var strings = BlockActionStrings()

    public init(session: TerminalSession, strings: BlockActionStrings = BlockActionStrings()) {
        self.session = session
        self.strings = strings
    }

    public var body: some View {
        if BlockControls.showsStop(
            isOn: session.configuration.input.showStop, showsRunning: session.showsRunning,
            lastBlockFinished: session.blocks.last.map { $0.finishedAt != nil })
        {
            Button(strings.stop, action: session.interrupt)
                .buttonStyle(StopButtonStyle(tint: Color(rgb: session.configuration.appearance.theme.foreground).opacity(FixedStyle.stopInk)))
                .help(strings.stopHelp)
        }
    }
}

/// Only its text until the pointer is over it, when a pill of the same colour lights behind it.
struct StopButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, tint: tint) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: FixedStyle.stopFont, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, FixedStyle.stopPadding)
                .frame(minWidth: FixedStyle.stopMinWidth, minHeight: FixedStyle.stopMinHeight)
                .background(Capsule().fill(tint.opacity(configuration.isPressed ? FixedStyle.blockBarPressedFill : hovering ? FixedStyle.blockBarHoverFill : 0)))
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}
