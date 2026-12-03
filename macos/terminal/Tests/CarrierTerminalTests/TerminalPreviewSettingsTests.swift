@testable import CarrierTerminal
import AppKit
import SwiftUI
import Testing

/// Every setting of the configuration either changes a scene of `TerminalPreview` or is named here as one that never shows in a preview, with the reason.
/// A setting added to `TerminalConfiguration` later and not listed fails `everySettingIsDrawnByASceneOrNamedAsNeverShown`, naming it.
/// What a scene "changes" is its layout (what it holds) or its picture (the view, rendered into pixels offscreen: no window).
struct TerminalPreviewSettingsTests {
    /// One setting, in the scene and state where it shows: `base` puts the scene in that state (a bar cursor, a margin around the hover), `change` is the one value that moves.
    struct Look: Sendable, CustomTestStringConvertible {
        let path: String
        let scene: PreviewScene
        let simulate: @Sendable (inout PreviewSimulation) -> Void
        let base: @Sendable (inout TerminalConfiguration) -> Void
        let change: @Sendable (inout TerminalConfiguration) -> Void
        var testDescription: String { "\(path) in the \(scene) scene" }

        init(_ path: String, _ scene: PreviewScene, simulate: @escaping @Sendable (inout PreviewSimulation) -> Void = { _ in },
             base: @escaping @Sendable (inout TerminalConfiguration) -> Void = { _ in }, _ change: @escaping @Sendable (inout TerminalConfiguration) -> Void) {
            self.path = path
            self.scene = scene
            self.simulate = simulate
            self.base = base
            self.change = change
        }
    }

    typealias Sim = @Sendable (inout PreviewSimulation) -> Void
    static let hover: Sim = { $0.pointerOverBlock = true }
    static let running: Sim = { $0.runningCommand = true }
    static let completion: Sim = { $0.list = .completion }
    static let narrow: Sim = { $0.paneWidth = 280 }
    static let pink = RGB(hex: 0xFF00FF)

    /// The settings a scene draws, by their path in `TerminalConfiguration`.
    static let looks: [Look] = [
        // Style and theme
        Look("appearance.backgroundOpacity", .carrierStyle, simulate: { $0.translucentWindow = true }) { $0.appearance.backgroundOpacity = 0.3 },
        Look("appearance.horizontalPadding", .carrierStyle) { $0.appearance.horizontalPadding = 24 },
        Look("appearance.verticalPadding", .carrierStyle) { $0.appearance.verticalPadding = 24 },
        Look("appearance.minimumContrast", .classicStyle) { $0.appearance.minimumContrast = 21 },
        // Colors
        Look("appearance.theme.foreground", .colors) { $0.appearance.theme.foreground = pink },
        Look("appearance.theme.background", .colors) { $0.appearance.theme.background = pink },
        Look("appearance.theme.bold", .colors) { $0.appearance.theme.bold = pink },
        Look("appearance.boldAsBright", .colors) { $0.appearance.boldAsBright = true },
        Look("appearance.theme.cursor", .colors) { $0.appearance.theme.cursor = pink },
        Look("appearance.theme.cursorText", .colors) { $0.appearance.theme.cursorText = pink },
        Look("appearance.theme.selection", .colors) { $0.appearance.theme.selection = pink },
        Look("appearance.theme.selectionText", .colors) { $0.appearance.theme.selectionText = pink },
        Look("appearance.theme.searchMatch", .colors) { $0.appearance.theme.searchMatch = pink },
        Look("appearance.theme.searchCurrent", .colors) { $0.appearance.theme.searchCurrent = pink },
        Look("appearance.searchMatchTint", .colors) { $0.appearance.searchMatchTint = 0.9 },
        Look("appearance.searchTextContrast", .colors) { $0.appearance.searchTextContrast = 21 },
    ] + (0..<16).map { index in Look("appearance.theme.palette.\(index)", .colors) { $0.appearance.theme.palette[index] = pink } } + [
        // Text
        Look("appearance.fontName", .text) { $0.appearance.fontName = "Menlo" },
        Look("appearance.fontSize", .text) { $0.appearance.fontSize = 20 },
        // no installed font is sure to have the programming ligatures (`!=`), but Palatino has the text ones (`fi`, `fl`), which the same setting turns off
        Look("appearance.ligatures", .text, base: { $0.appearance.fontName = "Palatino" }) { $0.appearance.ligatures = false },
        Look("appearance.thickenFont", .text) { $0.appearance.thickenFont = true },
        Look("appearance.lineHeight", .text) { $0.appearance.lineHeight = 1.5 },
        Look("appearance.faintOpacity", .text) { $0.appearance.faintOpacity = 0.9 },
        Look("appearance.underlineThickness", .text) { $0.appearance.underlineThickness = 4 },
        Look("appearance.strikethroughThickness", .text) { $0.appearance.strikethroughThickness = 4 },
        Look("appearance.fallbackFonts", .text) { $0.appearance.fallbackFonts = ["Menlo"] },
        // Cursor
        Look("appearance.cursorShape", .cursor) { $0.appearance.cursorShape = .bar },
        Look("appearance.cursorThickness", .cursor, base: { $0.appearance.cursorShape = .bar }) { $0.appearance.cursorThickness = 6 },
        Look("appearance.unfocusedCursorStroke", .cursor, simulate: { $0.windowWithoutFocus = true }) { $0.appearance.unfocusedCursorStroke = 4 },
        // Blocks
        Look("blocks.spacing", .blocks) { $0.blocks.spacing = 20 },
        Look("blocks.showDividers", .blocks) { $0.blocks.showDividers = false },
        Look("blocks.dividerOpacity", .blocks) { $0.blocks.dividerOpacity = 0.8 },
        Look("blocks.dividerThickness", .blocks) { $0.blocks.dividerThickness = 4 },
        Look("blocks.showDuration", .blocks) { $0.blocks.showDuration = false },
        Look("blocks.headerFontStep", .blocks) { $0.blocks.headerFontStep = 6 },
        Look("blocks.headerGap", .blocks) { $0.blocks.headerGap = 12 },
        Look("blocks.headerOpacity", .blocks) { $0.blocks.headerOpacity = 1 },
        Look("blocks.statusBars.succeeded", .blocks) { $0.blocks.statusBars.succeeded = true },
        Look("blocks.statusBars.failed", .blocks) { $0.blocks.statusBars.failed = false },
        Look("blocks.statusBars.running", .blocks) { $0.blocks.statusBars.running = false },
        Look("blocks.colors", .blocks, base: { $0.blocks.statusBars.succeeded = true }) {
            var colors = BlockColors(theme: $0.appearance.theme)
            colors.succeeded = pink
            $0.blocks.colors = colors
        },
        Look("blocks.colors", .blocks) {
            var colors = BlockColors(theme: $0.appearance.theme)
            colors.failed = pink
            $0.blocks.colors = colors
        },
        Look("blocks.colors", .blocks) {
            var colors = BlockColors(theme: $0.appearance.theme)
            colors.running = pink
            $0.blocks.colors = colors
        },
        Look("blocks.statusBarWidth", .blocks) { $0.blocks.statusBarWidth = 6 },
        Look("blocks.statusBarGap", .blocks) { $0.blocks.statusBarGap = 12 },
        Look("blocks.statusBarInset", .blocks) { $0.blocks.statusBarInset = 8 },
        Look("blocks.tintFailures", .blocks) { $0.blocks.tintFailures = false },
        Look("blocks.failureTintOpacity", .blocks) { $0.blocks.failureTintOpacity = 0.5 },
        Look("blocks.hover.color", .blocks, simulate: hover) { $0.blocks.hover.color = pink },
        Look("blocks.hover.tint", .blocks, simulate: hover) { $0.blocks.hover.tint = 0.5 },
        Look("blocks.hover.border", .blocks, simulate: hover) { $0.blocks.hover.border = true },
        Look("blocks.hover.borderDarkening", .blocks, simulate: hover, base: { $0.blocks.hover.border = true }) { $0.blocks.hover.borderDarkening = 1 },
        Look("blocks.hover.margin", .blocks, simulate: hover) { $0.blocks.hover.margin = 12 },
        Look("blocks.hover.cornerRadius", .blocks, simulate: hover, base: { $0.blocks.hover.margin = 8 }) { $0.blocks.hover.cornerRadius = 16 },
        Look("blocks.pinCommand", .blocks) { $0.blocks.pinCommand = false },
        Look("blocks.pinnedInset", .blocks) { $0.blocks.pinnedInset = 16 },
        Look("blocks.foldedTabWidth", .blocks) { $0.blocks.foldedTabWidth = 80 },
        Look("blocks.foldedTabHeight", .blocks) { $0.blocks.foldedTabHeight = 40 },
        Look("blocks.foldedTabCornerRadius", .blocks) { $0.blocks.foldedTabCornerRadius = 12 },
        Look("blocks.foldedTabBorderWidth", .blocks) { $0.blocks.foldedTabBorderWidth = 4 },
        Look("blocks.chevronWidth", .blocks) { $0.blocks.chevronWidth = 4 },
        Look("blocks.showBar", .blocks, simulate: hover) { $0.blocks.showBar = false },
        Look("blocks.actions", .blocks, simulate: hover) { $0.blocks.actions.remove(.copyCommand) },
        Look("blocks.actions", .blocks, simulate: hover) { $0.blocks.actions.remove(.copyOutput) },
        Look("blocks.actions", .blocks, simulate: hover) { $0.blocks.actions.remove(.selectOutput) },
        Look("blocks.actions", .blocks, simulate: hover) { $0.blocks.actions.remove(.runAgain) },
        // Command line, the line mode
        Look("input.chips", .commandLine) { $0.input.chips = [.time, .directory] },
        Look("input.autosuggestions", .commandLine) { $0.input.autosuggestions = false },
        Look("input.showStop", .commandLine, simulate: running) { $0.input.showStop = false },
        Look("input.editorMaxLines", .commandLine) { $0.input.editorMaxLines = 2 },
        Look("input.chipWeight", .commandLine) { $0.input.chipWeight = .bold },
        Look("input.chipCornerRadius", .commandLine) { $0.input.chipCornerRadius = 16 },
        Look("input.chipGap", .commandLine) { $0.input.chipGap = 14 },
        Look("input.chipIconGap", .commandLine) { $0.input.chipIconGap = 12 },
        Look("input.chipFontStep", .commandLine) { $0.input.chipFontStep = 6 },
        Look("input.chipPaddingX", .commandLine) { $0.input.chipPaddingX = 14 },
        Look("input.chipPaddingY", .commandLine) { $0.input.chipPaddingY = 10 },
        Look("input.chipBackgroundOpacity", .commandLine) { $0.input.chipBackgroundOpacity = 0.5 },
        Look("input.chipBorderOpacity", .commandLine) { $0.input.chipBorderOpacity = 0.9 },
        Look("input.chipDimmedOpacity", .commandLine, simulate: running) { $0.input.chipDimmedOpacity = 0.1 },
        Look("input.suggestionOpacity", .commandLine) { $0.input.suggestionOpacity = 1 },
        Look("input.inactiveOpacity", .commandLine, simulate: running) { $0.input.inactiveOpacity = 1 },
        // Command line, the lists mode
        Look("input.completions", .lists, simulate: completion) { $0.input.completions = false },
        Look("input.completionLimit", .lists, simulate: completion) { $0.input.completionLimit = 10 },
        Look("input.historyMenuMatches", .lists) { $0.input.historyMenuMatches = 10 },
        Look("input.menuRows", .lists) { $0.input.menuRows = 3 },
        Look("input.menuRowExtra", .lists) { $0.input.menuRowExtra = 24 },
        Look("input.menuRowGap", .lists) { $0.input.menuRowGap = 12 },
        Look("input.menuRowCornerRadius", .lists) { $0.input.menuRowCornerRadius = 16 },
        Look("input.menuPaddingX", .lists) { $0.input.menuPaddingX = 24 },
        Look("input.menuIconGap", .lists, simulate: completion) { $0.input.menuIconGap = 16 },
        Look("input.menuIconWidth", .lists, simulate: completion) { $0.input.menuIconWidth = 32 },
        Look("input.menuIconOpacity", .lists, simulate: completion) { $0.input.menuIconOpacity = 1 },
        Look("input.menuIconFontStep", .lists, simulate: completion) { $0.input.menuIconFontStep = 0 },
        Look("input.menuTextOpacity", .lists) { $0.input.menuTextOpacity = 1 },
        Look("input.menuEmptyOpacity", .lists, simulate: { $0.emptyList = true }) { $0.input.menuEmptyOpacity = 1 },
        Look("input.menuFooterOpacity", .lists) { $0.input.menuFooterOpacity = 1 },
        Look("input.menuFooterFontStep", .lists) { $0.input.menuFooterFontStep = 0 },
        // Command line, the search mode
        Look("find.material", .search) { $0.find.material = .ultraThick },
        Look("find.padding", .search) { $0.find.padding = 16 },
        Look("find.cornerRadius", .search) { $0.find.cornerRadius = 24 },
        Look("find.margin", .search) { $0.find.margin = 24 },
        Look("find.spacing", .search) { $0.find.spacing = 16 },
        Look("find.fieldMinWidth", .search, simulate: narrow) { $0.find.fieldMinWidth = 60 },
        Look("find.fieldMaxWidth", .search) { $0.find.fieldMaxWidth = 120 },
        Look("find.countMinWidth", .search) { $0.find.countMinWidth = 120 },
    ]

    /// The settings that never show in a preview, by their path or the start of it, and why.
    static let neverShown: [String: String] = [
        "style": "it chooses the scene (the app draws carrierStyle or classicStyle): each scene is drawn in its own style",
        "appearance.cursorBlink": "a preview is a still picture, drawn at the cursor's on phase",
        "appearance.cursorBlinkInterval": "a preview is a still picture, so there is no time to blink over",
        "blocks.runningRevealDelay": "a timing: how long a command runs before its block shows as running",
        "input.historySize": "how many commands are remembered, not how the list looks: the list shows a fixed fake history",
        "input.historyFileMaxBytes": "how much of the history file is read, not how the list looks",
        "behavior.": "what keys, the mouse, the clipboard, the bell and scrolling do is behaviour, which a still picture cannot show",
        "shell.": "the shell a pane runs and its environment: a preview has no shell",
    ]

    // MARK: A changed value changes the scene

    @MainActor static func signature(_ scene: PreviewScene, _ configuration: TerminalConfiguration, _ simulation: PreviewSimulation) -> [AnyHashable] {
        let renderer = ImageRenderer(content: TerminalPreview(configuration: configuration, scene: scene, simulation: simulation).environment(\.colorScheme, .dark))
        renderer.scale = 1
        let pixels = renderer.cgImage?.dataProvider?.data as Data?
        return [AnyHashable(pixels), AnyHashable(PreviewDigest(TerminalPreviewLayout.make(scene: scene, configuration: configuration, simulation: simulation)))]
    }

    /// A layout as one hashable value (it is Equatable, and the signature compares both parts).
    struct PreviewDigest: Hashable {
        let text: String
        init(_ layout: TerminalPreviewLayout?) { text = String(describing: layout) }
    }

    @MainActor @Test(arguments: looks) func aChangedValueChangesWhatTheSceneDraws(_ look: Look) {
        var simulation = PreviewSimulation()
        look.simulate(&simulation)
        var base = TerminalConfiguration()
        look.base(&base)
        var changed = base
        look.change(&changed)
        #expect(base != changed, "the change changes the configuration")
        #expect(Self.signature(look.scene, base, simulation) != Self.signature(look.scene, changed, simulation), "\(look.testDescription)")
    }

    // MARK: Every setting is accounted for

    /// The path of every setting in a value, found by reflection as the app's completeness test does: the package's own structs are groups, a colour is one setting,
    /// the palette is one per colour, and an optional, a list or a number is one.
    static func settingPaths(of value: Any, prefix: String = "") -> [String] {
        if type(of: value) == [RGB].self, let colours = value as? [RGB] { return colours.indices.map { "\(prefix).\($0)" } }
        let typeName = String(reflecting: type(of: value))
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .struct, typeName.hasPrefix("CarrierTerminal."), typeName != String(reflecting: RGB.self) else { return [prefix] }
        return mirror.children.flatMap { settingPaths(of: $0.value, prefix: prefix.isEmpty ? ($0.label ?? "?") : prefix + "." + ($0.label ?? "?")) }
    }

    static func isNamedAsNeverShown(_ path: String) -> Bool { neverShown.keys.contains { $0 == path || ($0.hasSuffix(".") && path.hasPrefix($0)) } }

    @Test func everySettingIsDrawnByASceneOrNamedAsNeverShown() {
        let settings = Self.settingPaths(of: TerminalConfiguration())
        let drawn = Set(Self.looks.map(\.path))
        let left = settings.filter { drawn.contains($0) == false && Self.isNamedAsNeverShown($0) == false }
        #expect(left.isEmpty, "a setting no scene draws and no reason names (add a Look, or name it in neverShown): \(left)")
        let stale = drawn.filter { settings.contains($0) == false } + Self.neverShown.keys.filter { key in settings.contains { $0 == key || ($0.hasPrefix(key) && key.hasSuffix(".")) } == false }
        #expect(stale.isEmpty, "named here but not a setting of the package: \(stale)")
        #expect(drawn.contains("style") == false && Self.neverShown.values.allSatisfy { $0.isEmpty == false })
        #expect(settings.count > 130, "the walk found the whole configuration")
    }

    @Test func everySceneHasASettingThatChangesIt() {
        #expect(Set(Self.looks.map(\.scene)) == Set(PreviewScene.allCases))
    }
}
