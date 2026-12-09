import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// The preview of a Settings › Terminal screen: a block of the screen's own content, headed "Preview", with the scene of the package that the screen has (`scene`) drawn by it from what the panes
/// are given (`TerminalPreviewView`) in the pane's own container (`terminalSurfaceCard`), so every control of the screen redraws it at once. It has no control, highlight, callout or helper text:
/// the state it is drawn in comes from `touchedRow`, the row the person last changed or focused on the screen (nil for none), so it shows what that row edits and the plain state for any other.
/// The container is as wide as the screen's cards and the scene as wide as it is inside (less the glass's rim; the search keeps its own pane width), at least 640 pt and scaled down where the window is narrower.
struct TerminalScenePreview: View {
    let screen: TerminalScreen
    var touchedRow: String?
    /// Why the screen is hidden, if it is: Command line then keeps the Search mode alone, for its find bar.
    var hidden: [TerminalHiddenCause] = []
    @AppStorage(Preference.terminalStyle) private var style
    @AppStorage(Preference.appearanceGlass) private var glassOn
    @State private var width: CGFloat = 640

    /// The width the scene has inside the container: the container's less the glass's rim round it. A scene as wide as the container would make the container wider than the room, measured and drawn wider again with no end.
    private var room: CGFloat { max(0, width - 2 * TerminalSurfaceCard.inset(glassOn: glassOn)) }

    private var scene: PreviewScene {
        switch screen {
        case .styleAndTheme: style == .classic ? .classicStyle : .carrierStyle
        case .colors: .colors
        case .text: .text
        case .cursor: .cursor
        case .blocks: .blocks
        case .commandLine:
            switch TerminalCommandLinePreviewState(touching: touchedRow).shownMode(hidden: hidden) {
            case .line: .commandLine
            case .lists: .lists
            case .search: .search
            }
        default: .colors
        }
    }

    /// The states the touched row needs: the cursor of a window without focus for the outline's row, the pointer over a block for the hover's, the bar's and the actions', and the Command
    /// line's running command, empty list and list for its rows.
    private var simulation: PreviewSimulation {
        var simulation = PreviewSimulation()
        simulation.roomWidth = room
        guard let touchedRow else { return simulation }
        simulation.windowWithoutFocus = screen == .cursor && touchedRow == "unfocused-cursor-stroke"
        simulation.pointerOverBlock = screen == .blocks && TerminalSettingsTable.simulatesPointerOverBlock.contains(touchedRow)
        if screen == .commandLine {
            let state = TerminalCommandLinePreviewState(touching: touchedRow)
            simulation.runningCommand = state.runningCommand
            simulation.emptyList = state.emptyList
            simulation.list = state.list == .history ? .history : .completion
        }
        return simulation
    }

    var body: some View {
        let scene = scene, simulation = simulation
        // the pane's container is as wide as the group's cards and the scene as wide as the container, or at 640 pt scaled down to the room there is, with the height it has at that scale
        let fitted = min(room, scene.width(simulation))
        let height = scene.height * fitted / scene.width(simulation)
        SettingsGroup(title: Copy.piecePreview(), card: false) {
            TerminalPreviewView(preferences: AppPreferences(), scene: scene, simulation: simulation, size: CGSize(width: fitted, height: height))
                // `minWidth: 0` keeps the frame at the room it is offered, so what is measured never depends on how wide the preview came out
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        }
    }
}
