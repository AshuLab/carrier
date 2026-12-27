import CarrierCore
import CarrierUI
import SwiftUI

/// How the app looks: the theme with its color scheme, accent and tint, the layout of the window (cards, border, whether surfaces
/// are glass and whether the sidebar is solid, with a drawing of it), the picture behind the window, the text size and density of the interface, the icons, the states
/// told apart by shape, and the font of code and output, each with a sample that follows the choice.
struct AppearanceTabView: View {
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var theme
    @AppStorage(Preference.appearanceAccent) private var accentName
    @AppStorage(Preference.appearanceTint) private var tint
    @AppStorage(Preference.appearanceTranslucent) private var translucentChoice
    @AppStorage(Preference.appearanceGlass) private var glass
    @AppStorage(Preference.appearanceCards) private var cards
    @AppStorage(Preference.appearanceCardBorder) private var cardBorder
    @AppStorage(Preference.appearanceSidebarSolid) private var sidebarSolid
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @AppStorage(Preference.appearanceTextSize) private var textSize
    @AppStorage(Preference.appearanceIconWeight) private var iconWeight
    @AppStorage(Preference.appearanceIconSet) private var iconSet
    @AppStorage(Preference.appearanceFileIconSet) private var fileIconSet
    @AppStorage(Preference.appearanceDensity) private var density
    @AppStorage(Preference.appearanceMonoFamily) private var family
    @AppStorage(Preference.appearanceMonoSize) private var codeSize
    @AppStorage(Preference.appearanceMonoLineHeight) private var lineHeight
    @AppStorage(Preference.appearanceMonoLigatures) private var ligatures
    @AppStorage(Preference.appearanceMonoWrap) private var wrapLongLines
    @AppStorage(Preference.appearanceMonoLineNumbers) private var lineNumbers

    private var accent: Binding<AccentColor?> {
        Binding(get: { accentName.flatMap(AccentColor.init(rawValue:)) }, set: { accentName = $0?.rawValue })
    }

    private func codePreview() -> some View {
        SettingsPreview { CodeBlockView(language: "swift", code: appearanceCodeSample) }
    }

    /// A few of the icons as they are drawn now, larger than in a row so the stroke the weight sets can be seen.
    private var iconsPreview: some View {
        SettingsPreview {
            // the interface's icons over the files'; each row wraps when the text size and the window leave less than its ten icons need
            VStack(spacing: Tokens.Space.s16) {
                FlowLayout(spacing: Tokens.Space.s22) {
                    ForEach([AppIcon.search, .settings, .folder, .copy, .bell, .trash, .refresh, .lock, .microphone, .terminal], id: \.self) { Glyph($0, size: 22) }
                }
                .foregroundStyle(.primary)
                FlowLayout(spacing: Tokens.Space.s22) {
                    ForEach(["src/", "docs/", "a.ts", "a.swift", "a.py", "package.json", "README.md", "a.css", "Dockerfile", ".gitignore"], id: \.self) {
                        FileIconView(path: $0, size: 22)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @AppStorage(Preference.appearanceStatesByShape) private var statesByShape
    /// The four states as the app draws them now, with or without their symbols, larger than they are in a row so the mark inside reads.
    private func statesPreview(_ page: AppearancePage) -> some View {
        SettingsPreview {
            // together in the middle, not one to a quarter of the width
            HStack(alignment: .top, spacing: Tokens.Space.none) {
                state(page.stateWorking) { StateGlyph(state: .running) }
                state(page.stateNeedsAttention) { StateGlyph(state: .needsYou, attention: .input) }
                state(page.stateReady) { StateGlyph(state: .ready) }
                state(page.stateProblem) { StateGlyph(state: .needsYou, attention: .error) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func state(_ title: String, @ViewBuilder glyph: () -> some View) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            // at its own size: scaling the 20-point glyph up scaled its pixels, and the ring (a layer) showed them
            glyph().frame(width: 28, height: 28)
            Text(title).scaledFont(12).foregroundStyle(.secondary)
        }
        .frame(width: 120)
    }

    /// The drawing of the window, then what it follows; the border can only be used while the panels are cards.
    private func layoutGroup(_ page: AppearancePage) -> some View {
        let layout = LayoutMetrics(cards: cards, border: cardBorder)
        let sidebarColor = sidebarSolid ? Color(solidSidebarBackdrop(theme, scheme: scheme == .dark ? .dark : .light, tint: tint).color) : nil
        return SettingsGroup(id: "layout", title: page.layout, footer: reduceTransparency ? page.glassReduced : nil) {
            SettingsPreview { LayoutPreview(layout: layout, glass: glass, sidebarColor: sidebarColor) }
            SettingsTabRow(id: "cards", title: page.cards.title, detail: page.cards.detail) {
                Toggle(page.cards.title, isOn: $cards).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(id: "border", title: page.cardBorder.title, detail: cards ? page.cardBorder.detail : page.cardBorderOff) {
                Toggle(page.cardBorder.title, isOn: $cardBorder).labelsHidden().toggleStyle(.switch).disabled(cards == false)
            }
            SettingsTabRow(id: "surfaces", title: page.surfaces.title, detail: page.surfaces.detail) {
                SegmentedChoice(
                    options: [(value: true, title: Copy.choiceSurfaceGlass(), icon: nil), (value: false, title: Copy.choiceSurfaceFlat(), icon: nil)],
                    selection: $glass)
            }
            SettingsTabRow(id: "sidebar", title: page.sidebar.title, detail: page.sidebar.detail) {
                SegmentedChoice(
                    options: [(value: false, title: Copy.choiceSidebarSeeThrough(), icon: nil), (value: true, title: Copy.choiceSidebarSolid(), icon: nil)],
                    selection: $sidebarSolid)
            }
        }
    }

    /// Back to the defaults, and the picture's copy goes with its choice: nothing would name it any more.
    private func resetPage() {
        let preferences = AppPreferences()
        BackgroundImageStore(folder: currentCarrierFolder()).delete(preferences.value(Preference.appearanceBackgroundImage))
        preferences.reset(.appearance)
    }

    var body: some View {
        let page = appearancePage(textSize: textSize, iconWeight: iconWeight, codeSize: Int(codeSize))
        SettingsPageBody(reset: resetPage) {
            SettingsGroup(id: "theme", title: page.theme) {
                ThemeGallery(
                    cells: Theme.allCases.map { ThemeCell(id: $0.rawValue, title: $0.title(), theme: $0) },
                    chosen: theme.rawValue, action: { theme = Theme(rawValue: $0) ?? theme })
                    .settingsFlushSides()
                SettingsTabRow(id: "color-scheme", title: page.colorScheme.title, detail: page.colorScheme.detail) {
                    ChoicePopUp(label: page.colorScheme.title, options: ColorSchemeChoice.allCases.map { (value: $0, title: $0.title()) }, selection: $colorScheme)
                }
                SettingsTabRow(id: "accent-color", title: page.accent.title, detail: page.accent.detail) {
                    AccentSwatches(theme: theme, scheme: scheme == .dark ? .dark : .light, accent: accent)
                }
                SettingsTabRow(id: "tint-the-windows", title: page.tint.title, detail: page.tint.detail) {
                    ChoicePopUp(label: page.tint.title, options: Tint.allCases.map { (value: $0, title: $0.title()) }, selection: $tint)
                }
                SettingsTabRow(id: "translucent-windows", title: page.translucent.title, detail: page.translucent.detail) {
                    Toggle(page.translucent.title, isOn: Binding(
                        get: { translucentChoice ?? (reduceTransparency == false) }, set: { translucentChoice = $0 }
                    ))
                    .labelsHidden().toggleStyle(.switch)
                }
            }
            layoutGroup(page)
            AppearanceBackgroundGroup(page: page)
            SettingsGroup(id: "interface", title: page.interface) {
                SettingsTabRow(id: "text-size", title: page.textSize.title, detail: page.textSize.detail, first: true) {
                    ValueSlider(
                        value: Binding(get: { Double(textSize) }, set: { textSize = Int($0) }),
                        range: Double(TypeScale.range.lowerBound)...Double(TypeScale.range.upperBound), step: 5,
                        shown: Copy.terminalLookPercent(percent: String(textSize)), name: page.textSize.title, spoken: page.textSizeValue
                    )
                    .frame(width: settingsSliderWidth)
                }
                SettingsTabRow(id: "density", title: page.density.title, detail: page.density.detail) {
                    ChoicePopUp(label: page.density.title, options: Density.allCases.map { (value: $0, title: $0.title()) }, selection: $density)
                }
            }
            SettingsGroup(id: "icons", title: page.icons) {
                SettingsTabRow(id: "icon-set", title: page.iconSet.title, detail: page.iconSet.detail, first: true) {
                    ChoicePopUp(
                        label: page.iconSet.title, options: IconSet.allCases.map { (value: $0, title: $0.title()) },
                        selection: $iconSet
                    )
                }
                SettingsTabRow(id: "icon-weight", title: page.iconWeight.title, detail: page.iconWeight.detail) {
                    ValueSlider(
                        value: $iconWeight, range: IconWeight.range, step: IconWeight.step,
                        shown: iconWeight.formatted(.number.precision(.fractionLength(0...2))), name: page.iconWeight.title, spoken: page.iconWeightValue
                    )
                    .frame(width: settingsSliderWidth)
                }
                SettingsTabRow(id: "file-icon-set", title: page.fileIconSet.title, detail: page.fileIconSet.detail) {
                    ChoicePopUp(
                        label: page.fileIconSet.title, options: FileIconSet.allCases.map { (value: $0, title: $0.title()) },
                        selection: $fileIconSet
                    )
                }
                iconsPreview
            }
            SettingsGroup(id: "accessibility", title: page.accessibility) {
                SettingsTabRow(id: "tell-states-apart-by-shape", title: page.byShape.title, detail: page.byShape.detail, first: true) {
                    Toggle(page.byShape.title, isOn: $statesByShape).labelsHidden().toggleStyle(.switch)
                }
                statesPreview(page)
            }
            SettingsGroup(id: "code-and-output", title: page.code) {
                SettingsTabRow(id: "font", title: page.font.title, detail: page.font.detail, first: true) {
                    // a family that is no longer installed shows as the system's, as the views draw it
                    ChoicePopUp(
                        label: page.font.title, options: ([MonospaceSettings.systemFamily] + MonospaceStyle.installedFamilies).map { (value: $0, title: $0) },
                        selection: Binding(
                            get: { MonospaceStyle.installedFamilies.contains(family) ? family : MonospaceSettings.systemFamily },
                            set: { family = $0 }
                        )
                    )
                }
                SettingsTabRow(id: "size", title: page.size.title, detail: page.size.detail) {
                    ValueSlider(
                        value: $codeSize, range: Double(MonospaceSettings.sizeRange.lowerBound)...Double(MonospaceSettings.sizeRange.upperBound), step: 1,
                        shown: Copy.terminalLookPoints(points: String(Int(codeSize))), name: page.codeSize, spoken: page.codeSizeValue
                    )
                    .frame(width: settingsSliderWidth)
                }
                SettingsTabRow(id: "line-height", title: page.lineHeight.title, detail: page.lineHeight.detail) {
                    ChoicePopUp(label: page.lineHeight.title, options: LineHeight.allCases.map { (value: $0, title: $0.title()) }, selection: $lineHeight)
                }
                // the system's monospaced font, which also stands in for a family that is gone, has nothing to join
                let joins = MonospaceStyle.installedFamilies.contains(family)
                SettingsTabRow(id: "ligatures", title: page.ligatures.title, detail: joins ? page.ligatures.detail : Copy.appearanceLigaturesNone()) {
                    Toggle(page.ligatures.title, isOn: $ligatures).labelsHidden().toggleStyle(.switch).disabled(joins == false)
                }
                .foregroundStyle(joins ? Color.primary : Color.secondary)
                SettingsTabRow(id: "wrap-long-lines", title: page.wrap.title, detail: page.wrap.detail) {
                    Toggle(page.wrap.title, isOn: $wrapLongLines).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "line-numbers", title: page.lineNumbers.title, detail: page.lineNumbers.detail) {
                    Toggle(page.lineNumbers.title, isOn: $lineNumbers).labelsHidden().toggleStyle(.switch)
                }
                codePreview()
            }
        }
    }
}
