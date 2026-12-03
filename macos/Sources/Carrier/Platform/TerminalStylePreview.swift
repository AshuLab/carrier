import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// The preview pinned on a Settings › Terminal screen: a scene of the package, drawn by it from what the panes are given (`TerminalPreviewView`), so every control of the screen
/// redraws it at once. It shows no highlight, callout or helper text; the screen's own simulations are the `controls` under it, and the `header` has the control that switches its modes.
struct TerminalScenePreview<Controls: View, Header: View>: View {
    let screen: TerminalScreen
    let scene: PreviewScene
    var simulation = PreviewSimulation()
    @Binding var collapsed: Bool
    @ViewBuilder var controls: Controls
    @ViewBuilder var header: Header
    @State private var width: CGFloat = 640

    init(
        screen: TerminalScreen, scene: PreviewScene, simulation: PreviewSimulation = PreviewSimulation(), collapsed: Binding<Bool>, @ViewBuilder controls: () -> Controls,
        @ViewBuilder header: () -> Header
    ) {
        (self.screen, self.scene, self.simulation, _collapsed, self.controls, self.header) = (screen, scene, simulation, collapsed, controls(), header())
    }

    var body: some View {
        PinnedPreview(name: screen.title(), collapsed: $collapsed, height: scene.height) {
            // the pane is 640 wide, and smaller only where the window is narrower
            Color.clear.frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
                .overlay {
                    TerminalPreviewView(
                        preferences: AppPreferences(), scene: scene, simulation: simulation, size: CGSize(width: min(width - Tokens.Space.s20, scene.width(simulation)), height: scene.height))
                }
        } controls: {
            controls
        } header: {
            header
        }
        .padding(.horizontal, Tokens.Space.s24 + Tokens.Space.s4).padding(.vertical, Tokens.Space.s8)
        .frame(maxWidth: settingsColumnWidth).frame(maxWidth: .infinity)
    }
}

extension TerminalScenePreview where Header == EmptyView {
    init(screen: TerminalScreen, scene: PreviewScene, simulation: PreviewSimulation = PreviewSimulation(), collapsed: Binding<Bool>, @ViewBuilder controls: () -> Controls) {
        self.init(screen: screen, scene: scene, simulation: simulation, collapsed: collapsed, controls: controls, header: { EmptyView() })
    }
}

/// The preview of Style and theme: the Carrier or the Classic scene. Its one simulation, Translucent window, starts on when Translucent windows is on.
struct TerminalStylePreview: View {
    @Binding var collapsed: Bool
    @AppStorage(Preference.terminalStyle) private var style
    @State private var translucent = TerminalAppearanceMapper.resolveTranslucent(AppPreferences())

    private var simulation: PreviewSimulation {
        var simulation = PreviewSimulation()
        simulation.translucentWindow = translucent
        return simulation
    }

    var body: some View {
        TerminalScenePreview(screen: .styleAndTheme, scene: style == .classic ? .classicStyle : .carrierStyle, simulation: simulation, collapsed: $collapsed) {
            Toggle(Copy.terminalSimTranslucentWindow(), isOn: $translucent).toggleStyle(.switch)
        }
    }
}

/// The preview of Cursor: the pane and the cursor magnified beside it, with its one simulation, a window without the keys (`windowWithoutFocus`), which the page turns on for the outline.
struct TerminalCursorPreview: View {
    @Binding var windowWithoutFocus: Bool
    @Binding var collapsed: Bool

    private var simulation: PreviewSimulation {
        var simulation = PreviewSimulation()
        simulation.windowWithoutFocus = windowWithoutFocus
        return simulation
    }

    var body: some View {
        TerminalScenePreview(screen: .cursor, scene: .cursor, simulation: simulation, collapsed: $collapsed) {
            Toggle(Copy.terminalSimWindowWithoutFocus(), isOn: $windowWithoutFocus).toggleStyle(.switch)
        }
    }
}

/// The preview of Blocks: four blocks, with its one simulation, the pointer over a block (`pointerOver`), which the page turns on for the hover, the bar and its actions.
struct TerminalBlocksPreview: View {
    @Binding var pointerOver: Bool
    @Binding var collapsed: Bool

    private var simulation: PreviewSimulation {
        var simulation = PreviewSimulation()
        simulation.pointerOverBlock = pointerOver
        return simulation
    }

    var body: some View {
        TerminalScenePreview(screen: .blocks, scene: .blocks, simulation: simulation, collapsed: $collapsed) {
            Toggle(Copy.terminalSimPointerOverBlock(), isOn: $pointerOver).toggleStyle(.switch)
        }
    }
}

/// The preview of Command line: its Line mode (output, chips, a multi-line editor and Stop), its Lists mode (the history or the completion list over a one-line editor) or its Search mode
/// (a pane with highlighted matches and the ⌘F find bar), switched by the header's control, with the simulation of each mode: a running command, an empty list, or the pane's width. The page
/// moves the state when a row is changed or focused (`TerminalCommandLinePreviewState`). While `hidden` says the screen is hidden the find bar is all it has, so it draws Search alone, with no switch.
struct TerminalCommandLinePreview: View {
    @Binding var state: TerminalCommandLinePreviewState
    @Binding var collapsed: Bool
    var hidden: [TerminalHiddenCause] = []

    private var simulation: PreviewSimulation {
        var simulation = PreviewSimulation()
        simulation.runningCommand = state.runningCommand
        simulation.emptyList = state.emptyList
        simulation.list = state.list == .history ? .history : .completion
        simulation.paneWidth = state.paneWidth
        return simulation
    }

    var body: some View {
        let mode = state.shownMode(hidden: hidden)
        TerminalScenePreview(screen: .commandLine, scene: scene(mode), simulation: simulation, collapsed: $collapsed) {
            HStack(spacing: Tokens.Space.s12) {
                switch mode {
                case .line: Toggle(Copy.terminalSimRunningCommand(), isOn: $state.runningCommand).toggleStyle(.switch)
                case .lists:
                    SegmentedChoice(
                        options: [(.history, Copy.terminalListHistory(), nil), (.completion, Copy.terminalListCompletion(), nil)], selection: $state.list)
                    Toggle(Copy.terminalSimEmptyList(), isOn: $state.emptyList).toggleStyle(.switch)
                case .search:
                    Text(Copy.terminalSimPaneWidth())
                    Slider(value: $state.paneWidth, in: TerminalCommandLinePreviewState.paneWidthRange, step: 10)
                        .labelsHidden().frame(width: settingsSliderWidth).accessibilityLabel(Copy.terminalSimPaneWidth())
                        .accessibilityValue(Copy.terminalLookPointsSpoken(points: "\(Int(state.paneWidth))"))
                    Text(Copy.terminalLookPoints(points: "\(Int(state.paneWidth))")).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        } header: {
            if hidden.isEmpty {
                SegmentedChoice(
                    options: [(.line, Copy.terminalPreviewLine(), nil), (.lists, Copy.terminalPreviewLists(), nil), (.search, Copy.terminalPreviewSearch(), nil)], selection: $state.mode
                )
                .accessibilityLabel(Copy.terminalPreviewMode())
            }
        }
    }

    private func scene(_ mode: TerminalCommandLinePreviewState.Mode) -> PreviewScene {
        switch mode {
        case .line: .commandLine
        case .lists: .lists
        case .search: .search
        }
    }
}

/// The same scene as a pinned preview, drawn small for the card of its screen on the home.
struct TerminalSceneThumbnail: View {
    let scene: PreviewScene
    let size: CGSize

    var body: some View {
        TerminalPreviewView(preferences: AppPreferences(), scene: scene, size: size).clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tiny))
    }
}
