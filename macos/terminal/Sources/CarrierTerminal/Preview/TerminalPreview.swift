import AppKit
import SwiftUI

/// A picture of the terminal's look, drawn from a `TerminalConfiguration` over a static fake transcript: the package's own renderer for the grid and its own
/// views for the chips, the command line, the list and the find bar, so it cannot drift from a pane. It has no shell, no pty and no input: nothing in it takes a click or a key.
/// `TerminalPreviewLayout.make` says what it holds without drawing it.
public struct TerminalPreview: View {
    public let configuration: TerminalConfiguration
    public let scene: PreviewScene
    public var simulation: PreviewSimulation
    /// nil draws it at its own size (`TerminalPreviewLayout.size`); a size draws the same content smaller, to fit it (a host's pinned preview in a narrow window).
    public var size: CGSize?
    /// The words of the controls it draws (Stop, the bar over a block); English by default, as in a pane.
    public var strings: BlockActionStrings

    public init(configuration: TerminalConfiguration, scene: PreviewScene, simulation: PreviewSimulation = PreviewSimulation(), size: CGSize? = nil,
                strings: BlockActionStrings = BlockActionStrings()) {
        self.configuration = configuration
        self.scene = scene
        self.simulation = simulation
        self.size = size
        self.strings = strings
    }

    public var body: some View {
        if let content = TerminalPreviewLayout.content(scene: scene, configuration: configuration, simulation: simulation) {
            let natural = content.layout.size
            let scale = size.map { min($0.width / natural.width, $0.height / natural.height) } ?? 1
            PreviewDrawing(content: content, strings: strings)
                .frame(width: natural.width, height: natural.height, alignment: .topLeading)
                .clipped()
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: natural.width * scale, height: natural.height * scale, alignment: .topLeading)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension TerminalPreviewLayout {
    /// What a preview holds for `configuration`, `scene` and `simulation`, without drawing it; nil when the terminal could not start.
    public static func make(scene: PreviewScene, configuration: TerminalConfiguration, simulation: PreviewSimulation = PreviewSimulation()) -> TerminalPreviewLayout? {
        content(scene: scene, configuration: configuration, simulation: simulation)?.layout
    }

    static func content(scene: PreviewScene, configuration: TerminalConfiguration, simulation: PreviewSimulation) -> PreviewContent? {
        do {
            return try PreviewContent.make(scene: scene, configuration: configuration, simulation: simulation)
        } catch {
            NSLog("CarrierTerminal: could not build the \(scene) preview: \(error)")
            return nil
        }
    }
}

/// The scene as SwiftUI draws it: the pane's picture with the controls over it, the command line or the list under it, the find bar over it.
private struct PreviewDrawing: View {
    let content: PreviewContent
    let strings: BlockActionStrings

    private var config: TerminalConfiguration { content.configuration }
    private var look: TerminalConfiguration.Appearance { config.appearance }
    private var ink: Color { Color(rgb: look.theme.foreground) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if content.layout.hasBackdrop {
                LinearGradient(colors: [.blue, .purple, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            VStack(alignment: .leading, spacing: 0) {
                switch content.layout.scene {
                case .cursor: HStack(spacing: 0) { pane; magnifier }
                case .lists: list
                default: pane
                }
                if content.layout.editor != nil { commandLine }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(rgb: look.theme.background).opacity(look.backgroundOpacity))
        }
    }

    // MARK: The pane

    @ViewBuilder private var pane: some View {
        if let image = try? content.paneImage() {
            Image(decorative: image, scale: 2)
                .overlay(alignment: .topLeading) { bars }
                .overlay(alignment: .topTrailing) { findBar }
        }
    }

    /// The bar over the hovered block and the one on the pinned command, each only when the carrier style's `blocks.showBar` allows.
    @ViewBuilder private var bars: some View {
        let blocks = config.blocks
        if let frame = content.hovered, BlockControls.showsBars(style: config.style, showBar: blocks.showBar) {
            bar(on: frame, offering: blocks.actions)
        }
        if let pinned = content.pinned, let controls = pinned.controls,
           let offering = BlockControls.pinnedBarOffering(style: config.style, showBar: blocks.showBar, actions: blocks.actions) {
            bar(on: BlockFrame(block: pinned.block, rect: pinned.rect, header: controls, surface: look.theme.background), offering: offering, fold: {})
        }
    }

    private func bar(on frame: BlockFrame, offering: Set<BlockAction>, fold: (() -> Void)? = nil) -> some View {
        BlockBar.placed(frame: frame, offering: offering, canRerun: true, strings: strings, surfaceOpacity: look.backgroundOpacity >= 1 ? 1 : 0,
                        ink: look.theme.foreground, fold: fold)
    }

    @ViewBuilder private var findBar: some View {
        if let find = content.layout.find {
            FindBarRow(find: config.find, count: find.count, canStep: true, previous: {}, next: {}, done: {}) {
                TextField("Find", text: .constant("error")).textFieldStyle(.roundedBorder).frame(width: find.fieldWidth)
            }
        }
    }

    private var magnifier: some View {
        let k = Self.magnification(look.fontSize)
        return Group {
            if let image = try? content.magnifiedCursorImage(magnification: k) {
                Image(decorative: image, scale: 2).padding(.leading, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The cursor is shown at about 44 points of text.
    static func magnification(_ fontSize: CGFloat) -> CGFloat { 44 / fontSize }

    // MARK: The command line and the list

    private var commandLine: some View {
        let layout = content.layout, input = config.input
        let editor = layout.editor!
        return VStack(alignment: .leading, spacing: PreviewContent.commandLineGap) {
            if content.chips.isEmpty == false || editor.showsStop {
                HStack {
                    ChipRow(contents: content.chips, configuration: config)
                    Spacer(minLength: 0)
                    if editor.showsStop {
                        Button(strings.stop) {}
                            .buttonStyle(StopButtonStyle(tint: ink.opacity(FixedStyle.stopInk), fontSize: 12))
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(editor.lines.enumerated()), id: \.offset) { index, line in
                    let last = index == editor.lines.count - 1
                    (Text(line) + Text(last ? editor.suggestion ?? "" : "").foregroundColor(ink.opacity(input.suggestionOpacity)))
                        .frame(height: content.renderer.metrics.height, alignment: .leading)
                }
            }
            .font(Font(look.resolvedFont()))
            .foregroundStyle(ink)
            .opacity(CommandEditor.editorAlpha(input, isActive: editor.isInactive == false, showsRunning: editor.isInactive))
        }
        .padding(.horizontal, look.horizontalPadding)
        .padding(.top, PreviewContent.commandLineTop)
        .padding(.bottom, look.verticalPadding)
        .frame(height: content.commandLineHeight, alignment: .top)
    }

    @ViewBuilder private var list: some View {
        if let menu = content.menu {
            InputMenuContent(menu: menu, configuration: config) { _ in }
                .padding(.horizontal, look.horizontalPadding)
                .padding(.top, PreviewContent.commandLineTop)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}
