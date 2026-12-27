import Foundation

/// The words of the Appearance page: its seven groups, its rows with the line under each, what the sliders say to VoiceOver and the names of the states the preview shows.
/// The two numbers a line quotes (the text size and the weight of the icons) are the person's current values.
public struct AppearancePage: Equatable, Sendable {
    public let theme: String
    public let layout: String
    public let background: String
    public let interface: String
    public let icons: String
    public let accessibility: String
    public let code: String
    public let colorScheme: PageRowText
    public let textSize: PageRowText
    public let textSizeValue: String
    public let iconSet: PageRowText
    public let iconWeight: PageRowText
    public let iconWeightValue: String
    public let fileIconSet: PageRowText
    public let density: PageRowText
    public let byShape: PageRowText
    public let stateWorking: String
    public let stateNeedsAttention: String
    public let stateReady: String
    public let stateProblem: String
    public let accent: PageRowText
    public let tint: PageRowText
    public let translucent: PageRowText
    public let cards: PageRowText
    public let cardBorder: PageRowText
    /// What the Border row says while Cards is off, so the switch that cannot be used says why.
    public let cardBorderOff: String
    public let surfaces: PageRowText
    public let sidebar: PageRowText
    /// The note under Glass while the system's Reduce Transparency is on.
    public let glassReduced: String
    public let layoutPreview: String
    public let backgroundImage: PageRowText
    public let backgroundPresets: PageRowText
    public let backgroundBlur: PageRowText
    public let backgroundVeil: PageRowText
    public let backgroundSaturation: PageRowText
    /// The note under Background while the system's Reduce Transparency is on and a picture is chosen.
    public let backgroundHidden: String
    public let font: PageRowText
    public let size: PageRowText
    public let codeSize: String
    public let codeSizeValue: String
    public let lineHeight: PageRowText
    public let ligatures: PageRowText
    public let wrap: PageRowText
    public let lineNumbers: PageRowText
}

/// The sample under the code settings: a long line to wrap, and the pairs of characters a ligature joins.
public let appearanceCodeSample = """
    func total(_ lines: [Int]) -> Int {
        // a line that is longer than the room it has, so wrapping and scrolling sideways show: 0123456789 abcdefghij 0123456789
        lines.filter { $0 != 0 && $0 >= 1 }.reduce(0, +)
    }
    """

/// `iconWeight` is written with up to two decimals in the language of `locale`.
public func appearancePage(textSize: Int, iconWeight: Double, codeSize: Int, bundle: Bundle? = nil, locale: Locale = .current) -> AppearancePage {
    let weight = iconWeight.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    func row(_ title: String, _ detail: String) -> PageRowText { PageRowText(title: title, detail: detail) }
    let groups = (
        Copy.appearanceTheme(bundle: bundle, locale: locale), Copy.appearanceInterface(bundle: bundle, locale: locale),
        Copy.appearanceIcons(bundle: bundle, locale: locale), Copy.appearanceAccessibility(bundle: bundle, locale: locale),
        Copy.appearanceCode(bundle: bundle, locale: locale))
    let look = (
        row(Copy.appearanceColorScheme(bundle: bundle, locale: locale), Copy.appearanceColorSchemeDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceTextSize(bundle: bundle, locale: locale), Copy.appearanceTextSizeDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceIconSet(bundle: bundle, locale: locale), Copy.appearanceIconSetDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceIconWeight(bundle: bundle, locale: locale), Copy.appearanceIconWeightDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceDensity(bundle: bundle, locale: locale), Copy.appearanceDensityDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceByShape(bundle: bundle, locale: locale), Copy.appearanceByShapeDetail(bundle: bundle, locale: locale)))
    let fileIcons = row(Copy.appearanceFileIconSet(bundle: bundle, locale: locale), Copy.appearanceFileIconSetDetail(bundle: bundle, locale: locale))
    let color = (
        row(Copy.appearanceAccent(bundle: bundle, locale: locale), Copy.appearanceAccentDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceTint(bundle: bundle, locale: locale), Copy.appearanceTintDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceTranslucent(bundle: bundle, locale: locale), Copy.appearanceTranslucentDetail(bundle: bundle, locale: locale)))
    let layout = (
        row(Copy.appearanceCards(bundle: bundle, locale: locale), Copy.appearanceCardsDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceCardBorder(bundle: bundle, locale: locale), Copy.appearanceCardBorderDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceSurfaces(bundle: bundle, locale: locale), Copy.appearanceSurfacesDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceSidebar(bundle: bundle, locale: locale), Copy.appearanceSidebarDetail(bundle: bundle, locale: locale)))
    let background = (
        row(Copy.appearanceBackgroundImage(bundle: bundle, locale: locale), Copy.appearanceBackgroundImageDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceBackgroundPresets(bundle: bundle, locale: locale), Copy.appearanceBackgroundPresetsDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceBackgroundBlur(bundle: bundle, locale: locale), Copy.appearanceBackgroundBlurDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceBackgroundVeil(bundle: bundle, locale: locale), Copy.appearanceBackgroundVeilDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceBackgroundSaturation(bundle: bundle, locale: locale), Copy.appearanceBackgroundSaturationDetail(bundle: bundle, locale: locale)))
    let code = (
        row(Copy.appearanceFont(bundle: bundle, locale: locale), Copy.appearanceFontDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceSize(bundle: bundle, locale: locale), Copy.appearanceSizeDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceLineHeight(bundle: bundle, locale: locale), Copy.appearanceLineHeightDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceLigatures(bundle: bundle, locale: locale), Copy.appearanceLigaturesDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceWrap(bundle: bundle, locale: locale), Copy.appearanceWrapDetail(bundle: bundle, locale: locale)),
        row(Copy.appearanceLineNumbers(bundle: bundle, locale: locale), Copy.appearanceLineNumbersDetail(bundle: bundle, locale: locale)))
    return AppearancePage(
        theme: groups.0, layout: Copy.appearanceLayout(bundle: bundle, locale: locale), background: Copy.appearanceBackground(bundle: bundle, locale: locale), interface: groups.1, icons: groups.2, accessibility: groups.3, code: groups.4,
        colorScheme: look.0, textSize: look.1, textSizeValue: Copy.appearanceTextSizeValue(size: textSize, bundle: bundle, locale: locale),
        iconSet: look.2, iconWeight: look.3, iconWeightValue: weight, fileIconSet: fileIcons, density: look.4, byShape: look.5,
        stateWorking: Copy.appearanceStateWorking(bundle: bundle, locale: locale), stateNeedsAttention: Copy.appearanceStateNeedsAttention(bundle: bundle, locale: locale),
        stateReady: Copy.appearanceStateReady(bundle: bundle, locale: locale), stateProblem: Copy.appearanceStateProblem(bundle: bundle, locale: locale),
        accent: color.0, tint: color.1, translucent: color.2,
        cards: layout.0, cardBorder: layout.1, cardBorderOff: Copy.appearanceCardBorderOffDetail(bundle: bundle, locale: locale),
        surfaces: layout.2, sidebar: layout.3, glassReduced: Copy.appearanceGlassReduced(bundle: bundle, locale: locale), layoutPreview: Copy.appearanceLayoutPreview(bundle: bundle, locale: locale),
        backgroundImage: background.0, backgroundPresets: background.1, backgroundBlur: background.2, backgroundVeil: background.3, backgroundSaturation: background.4,
        backgroundHidden: Copy.appearanceBackgroundHidden(bundle: bundle, locale: locale),
        font: code.0, size: code.1, codeSize: Copy.appearanceCodeSize(bundle: bundle, locale: locale),
        codeSizeValue: Copy.appearanceCodeSizeValue(size: codeSize, bundle: bundle, locale: locale),
        lineHeight: code.2, ligatures: code.3, wrap: code.4, lineNumbers: code.5)
}
