import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// The preview pinned on a Settings › Terminal screen: a scene of the package, drawn by it from what the panes are given (`TerminalPreviewView`), so every control of the screen
/// redraws it at once. It shows no highlight, callout or helper text; the screen's own simulations are the `controls` under it.
struct TerminalScenePreview<Controls: View>: View {
    let screen: TerminalScreen
    let scene: PreviewScene
    var simulation = PreviewSimulation()
    @Binding var collapsed: Bool
    @ViewBuilder var controls: Controls
    @State private var width: CGFloat = 640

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
        }
        .padding(.horizontal, Tokens.Space.s24 + Tokens.Space.s4).padding(.vertical, Tokens.Space.s8)
        .frame(maxWidth: settingsColumnWidth).frame(maxWidth: .infinity)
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

/// The same scene as a pinned preview, drawn small for the card of its screen on the home.
struct TerminalSceneThumbnail: View {
    let scene: PreviewScene
    let size: CGSize

    var body: some View {
        TerminalPreviewView(preferences: AppPreferences(), scene: scene, size: size).clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tiny))
    }
}
