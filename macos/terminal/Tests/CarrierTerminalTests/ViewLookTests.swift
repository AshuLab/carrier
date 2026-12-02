@testable import CarrierTerminal
import AppKit
import SwiftUI
import Testing

/// The look values of the package's views (context chips, history and completions list, find bar, command line height):
/// the default draws as the literal it replaced, and a changed value reaches the layout or the pixels.
/// SwiftUI views are measured with a hosting view's fitting size and drawn with `ImageRenderer`, then read pixel by pixel.
@MainActor
struct ViewLookTests {
    typealias C = TerminalConfiguration
    typealias I = TerminalConfiguration.Input
    typealias F = TerminalConfiguration.Find

    // MARK: Measuring and drawing

    struct Bitmap {
        let width: Int, height: Int
        let pixels: [UInt8]
        func alpha(_ x: Int, _ y: Int) -> Int { Int(pixels[(y * width + x) * 4 + 3]) }
        /// The sum of the opacity of every pixel in the columns `xs` (all of them by default): how much ink there is.
        func ink(columns xs: ClosedRange<Int>? = nil) -> Double {
            var total = 0.0
            for y in 0..<height { for x in (xs ?? 0...(width - 1)) { total += Double(alpha(x, y)) / 255 } }
            return total
        }
        /// The first column with ink, and how much counts as ink (a stray antialiased pixel does not).
        func firstColumn(over threshold: Int = 40) -> Int? {
            (0..<width).first { x in (0..<height).contains { alpha(x, $0) > threshold } }
        }
    }

    func bitmap<V: View>(_ view: V) throws -> Bitmap {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        renderer.scale = 1
        let image = try #require(renderer.cgImage, "the view draws")
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Bitmap(width: image.width, height: image.height, pixels: pixels)
    }

    func size<V: View>(_ view: V) -> CGSize { NSHostingView(rootView: view).fittingSize }

    private func chip(_ text: String = "main", symbol: String? = nil, dimmed: Bool = false) -> ChipContent {
        ChipContent(text: text, symbol: symbol, color: RGB(hex: 0x98C379), dimmed: dimmed, help: "")
    }

    private func configure(_ change: (inout C) -> Void) -> C {
        var configuration = C()
        change(&configuration)
        return configuration.validated()
    }

    // MARK: Defaults

    @Test func theDefaultsAreTheLiteralsTheViewsHad() {
        let input = C().input, find = C().find
        #expect(input.chipGap == 6 && input.chipIconGap == 4 && input.chipFontStep == 2 && input.chipWeight == .regular)
        #expect(input.chipPaddingX == 6 && input.chipPaddingY == 3 && input.chipBackgroundOpacity == 0.04 && input.chipCornerRadius == 4)
        #expect(input.chipBorderOpacity == 0.12 && input.chipDimmedOpacity == 0.55)
        #expect(input.menuRowExtra == 8 && input.menuRowGap == 4 && input.menuRowCornerRadius == 4 && input.menuPaddingX == 8)
        #expect(input.menuIconGap == 8 && input.menuIconWidth == 14 && input.menuIconOpacity == 0.5 && input.menuIconFontStep == 3)
        #expect(input.menuTextOpacity == 0.75 && input.menuEmptyOpacity == 0.45 && input.menuFooterOpacity == 0.4 && input.menuFooterFontStep == 3)
        #expect(input.editorMaxLines == 8)
        #expect(find.material == .regular && find.padding == 6 && find.cornerRadius == 8 && find.margin == 8 && find.spacing == 6)
        #expect(find.fieldMinWidth == 120 && find.fieldMaxWidth == 240 && find.countMinWidth == 56)
    }

    @Test func aChipDefaultDrawsAsBefore() throws {
        // 14 pt terminal font: the chip's text is 12 pt, in the regular face (the old `.weight(.semibold)` never reached a font made from an NSFont), and the box is the text plus 6 and 3 around it
        let configuration = C()
        #expect(ChipBox.font(configuration).pointSize == 12 && ChipBox.font(configuration) == configuration.appearance.resolvedFont(size: 12))
        let box = size(ChipBox(content: chip("main"), configuration: configuration))
        let text = size(Text("main").font(Font(ChipBox.font(configuration))))
        #expect(box.width == text.width + 12 && box.height == text.height + 6)
        let view = ChipBox(content: chip(), configuration: configuration)
        let image = try bitmap(view)
        #expect(image.alpha(3, image.height / 2) == 10, "the fill is the foreground at 0.04 (10 of 255)")
    }

    /// The claim behind `chipWeight == .regular`: the old chain, `Font(nsFont).weight(.semibold)`, draws the very same pixels as no weight at all.
    @Test func theOldSemiboldModifierNeverChangedAChipsText() throws {
        let configuration = C()
        let font = ChipBox.font(configuration)
        func ink(_ font: Font) throws -> Double {
            try bitmap(Text("WWWWWW").font(font).foregroundStyle(.white).padding(2)).ink()
        }
        let old = try ink(Font(font).weight(.semibold))
        #expect(old == (try ink(Font(font))), "SwiftUI ignores .weight on a font made from an NSFont")
        #expect(old < (try ink(Font(configuration.appearance.resolvedFont(size: 12, weight: .semibold)))), "a semibold face does have more ink")
    }

    // MARK: Context chips

    @Test func theGapBetweenChipsIsASetting() {
        func width(_ gap: CGFloat) -> CGFloat {
            size(ChipRow(contents: [chip("a"), chip("b"), chip("c")], configuration: configure { $0.input.chipGap = gap })).width
        }
        #expect(width(10) - width(6) == 8, "two gaps, four points each")
        #expect(width(0) < width(6))
    }

    @Test func theGapBetweenAnIconAndItsTextIsASetting() {
        func width(_ gap: CGFloat) -> CGFloat { size(ChipBox(content: chip(symbol: "folder"), configuration: configure { $0.input.chipIconGap = gap })).width }
        #expect(width(10) - width(4) == 6)
        // a chip with no icon has no gap
        let plain = { (gap: CGFloat) in self.size(ChipBox(content: self.chip(), configuration: self.configure { $0.input.chipIconGap = gap })).width }
        #expect(plain(10) == plain(4))
    }

    @Test func theChipTextStepsDownFromTheTerminalFontAndStopsAtTheLeastSize() {
        func points(font: CGFloat, step: CGFloat) -> CGFloat {
            ChipBox.font(configure { $0.appearance.fontSize = font; $0.input.chipFontStep = step }).pointSize
        }
        #expect(points(font: 14, step: 2) == 12)
        #expect(points(font: 14, step: 0) == 14)
        #expect(points(font: 14, step: 6) == 9, "14 less 6 is 8: held at the least size, 9")
        #expect(points(font: 11, step: 6) == 9)
        // a smaller text makes a smaller chip
        let small = size(ChipBox(content: chip(), configuration: configure { $0.input.chipFontStep = 5 }))
        let normal = size(ChipBox(content: chip(), configuration: C()))
        #expect(small.width < normal.width && small.height < normal.height)
    }

    @Test func theChipPaddingIsASetting() {
        let normal = size(ChipBox(content: chip(), configuration: C()))
        let wide = size(ChipBox(content: chip(), configuration: configure { $0.input.chipPaddingX = 10 }))
        let tall = size(ChipBox(content: chip(), configuration: configure { $0.input.chipPaddingY = 7 }))
        #expect(wide.width - normal.width == 8 && wide.height == normal.height)
        #expect(tall.height - normal.height == 8 && tall.width == normal.width)
    }

    @Test func theChipWeightIsASetting() throws {
        func ink(_ weight: ChipWeight) throws -> Double {
            // no fill and no border: only the text is drawn
            try bitmap(ChipBox(content: chip("WWWWWW"), configuration: configure {
                $0.input.chipWeight = weight; $0.input.chipBackgroundOpacity = 0; $0.input.chipBorderOpacity = 0
            })).ink()
        }
        let (regular, medium, semibold, bold) = (try ink(.regular), try ink(.medium), try ink(.semibold), try ink(.bold))
        #expect(regular < medium && medium < semibold && semibold < bold)
        #expect(Set(ChipWeight.allCases.map(\.fontWeight)).count == 4)
        // a named family gives its nearest face
        func menlo(_ weight: ChipWeight) throws -> Double {
            try bitmap(ChipBox(content: chip("WWWWWW"), configuration: configure {
                $0.appearance.fontName = "Menlo"; $0.input.chipWeight = weight; $0.input.chipBackgroundOpacity = 0; $0.input.chipBorderOpacity = 0
            })).ink()
        }
        #expect(try menlo(.bold) > menlo(.regular))
    }

    @Test func theChipFillBorderAndCornersAreSettings() throws {
        func image(_ change: (inout C) -> Void) throws -> Bitmap {
            try bitmap(ChipBox(content: chip(), configuration: configure(change)))
        }
        let normal = try image { _ in }
        let middle = normal.height / 2
        // the fill: the foreground at the opacity, over nothing, inside the padding
        #expect(normal.alpha(3, middle) == 10)
        #expect(try image { $0.input.chipBackgroundOpacity = 0.3 }.alpha(3, middle) == 77)
        #expect(try image { $0.input.chipBackgroundOpacity = 0 }.alpha(3, middle) == 0)
        // the border: the edge pixel is the border over the fill
        let edge = normal.alpha(0, middle)
        #expect(edge > normal.alpha(3, middle))
        #expect(try image { $0.input.chipBorderOpacity = 0.6 }.alpha(0, middle) > edge)
        #expect(try image { $0.input.chipBorderOpacity = 0 }.alpha(0, middle) == normal.alpha(3, middle))
        // the corners: a radius leaves the corner pixel empty; none fills it
        #expect(normal.alpha(0, 0) < 20, "4 pt takes the corner off")
        #expect(try image { $0.input.chipCornerRadius = 0 }.alpha(0, 0) > 20)
        let round = try image { $0.input.chipCornerRadius = 16 }
        #expect(round.alpha(2, 2) < normal.alpha(2, 2), "a bigger radius reaches further in")
    }

    @Test func aChipThatSaysNothingIsDimmedToItsOpacity() throws {
        func ink(dimmed: Bool, opacity: Double) throws -> Double {
            try bitmap(ChipBox(content: chip("WWWWWW", dimmed: dimmed), configuration: configure {
                $0.input.chipDimmedOpacity = opacity; $0.input.chipBackgroundOpacity = 0; $0.input.chipBorderOpacity = 0
            })).ink()
        }
        let full = try ink(dimmed: false, opacity: 0.55)
        let dimmed = try ink(dimmed: true, opacity: 0.55)
        #expect(abs(dimmed / full - 0.55) < 0.05, "as before: 0.55 of the ink")
        #expect(abs(try ink(dimmed: true, opacity: 1) - full) < 0.5)
        #expect(try ink(dimmed: true, opacity: 0.2) < dimmed)
    }

    // MARK: The list

    private func item(_ display: String = "echo", kind: InputMenu.Item.Kind = .history) -> InputMenu.Item {
        InputMenu.Item(display: display, kind: kind, replacement: display)
    }

    private func row(_ item: InputMenu.Item, selected: Bool = false, _ configuration: C = C()) -> MenuRow {
        MenuRow(item: item, query: "", selected: selected, configuration: configuration)
    }

    @Test func aRowIsTheFontsLinePlusItsExtra() {
        let configuration = C()
        let font = configuration.appearance.resolvedFont()
        let line = (font.ascender - font.descender).rounded(.up)
        #expect(InputMenuView.rowHeight(configuration.appearance, configuration.input) == line + 8, "as before")
        let tall = configure { $0.input.menuRowExtra = 14 }
        #expect(InputMenuView.rowHeight(tall.appearance, tall.input) == line + 14)
        // and the row is that tall
        #expect(size(row(item(), tall)).height == line + 14)
    }

    @Test func theRowsPaddingGapsAndIconWidthAreSettings() throws {
        func width(_ kind: InputMenu.Item.Kind, _ change: (inout C) -> Void) -> CGFloat { size(row(item(kind: kind), configure(change))).width }
        let base = width(.file) { _ in }
        #expect(width(.file) { $0.input.menuPaddingX = 12 } - base == 8, "both sides")
        #expect(width(.file) { $0.input.menuIconGap = 12 } - base == 4)
        #expect(width(.file) { $0.input.menuIconWidth = 20 } - base == 6)
        // no icon, no gap and no icon width on a history row
        #expect(width(.history) { $0.input.menuIconGap = 12 } == width(.history) { _ in })
        // where the text starts follows the padding
        func start(_ padding: CGFloat) throws -> Int {
            let cfg = configure { $0.input.menuPaddingX = padding }
            return try #require(try bitmap(row(item("WWWW"), cfg).frame(width: 200)).firstColumn())
        }
        #expect(try start(20) - start(8) == 12)
    }

    @Test func theRowsCornersAndTheChosenRowAreSettings() throws {
        func corner(_ radius: CGFloat) throws -> Int {
            try bitmap(row(item(), selected: true, configure { $0.input.menuRowCornerRadius = radius }).frame(width: 120)).alpha(0, 0)
        }
        #expect(try corner(0) > 200, "the chosen row fills its corner")
        #expect(try corner(4) < 100, "4 pt, as before, takes it off")
        #expect(try corner(16) < (try corner(4)) + 1)
    }

    @Test func aRowThatIsNotChosenIsDrawnAtItsOpacity() throws {
        func ink(_ selected: Bool, _ opacity: Double) throws -> Double {
            // a selection colour of nothing would still be drawn: only the text is measured, on the transparent unselected row
            try bitmap(row(item("WWWWWW"), selected: selected, configure { $0.input.menuTextOpacity = opacity }).frame(width: 120)).ink()
        }
        let full = try ink(false, 1)
        #expect(abs(try ink(false, 0.75) / full - 0.75) < 0.05, "as before")
        #expect(try ink(false, 0.3) < (try ink(false, 0.75)))
    }

    @Test func theIconsOpacityAndSizeAreSettings() throws {
        // the icon sits in the columns of its width, after the padding
        func ink(_ change: (inout C) -> Void) throws -> Double {
            let cfg = configure(change)
            let pad = Int(cfg.input.menuPaddingX), width = Int(cfg.input.menuIconWidth)
            return try bitmap(row(item("", kind: .file), cfg).frame(width: 120)).ink(columns: pad...(pad + width))
        }
        let base = try ink { _ in }
        #expect(base > 0)
        #expect(abs(try ink { $0.input.menuIconOpacity = 1 } / base - 2) < 0.15, "0.5 doubled")
        #expect(try ink { $0.input.menuIconFontStep = 0 } > base, "a bigger icon has more ink")
        #expect(try ink { $0.input.menuIconFontStep = 6 } < base)
    }

    @Test func theEmptyLineAndTheFooterAreSettings() throws {
        let empty = InputMenu(kind: .history, items: [], query: "", original: "")
        func content(_ change: (inout C) -> Void) -> InputMenuContent { InputMenuContent(menu: empty, configuration: configure(change), accept: { _ in }) }
        // the empty list is the "no matches" line over the footer
        let base = size(content { _ in })
        #expect(size(content { $0.input.menuRowGap = 10 }).height - base.height == 6)
        #expect(size(content { $0.input.menuPaddingX = 14 }).width - base.width == 12, "both sides")
        #expect(size(content { $0.input.menuFooterFontStep = 0 }).height > base.height, "a bigger footer is taller")
        #expect(size(content { $0.input.menuFooterFontStep = 6 }).height < base.height)
        func ink(_ change: (inout C) -> Void) throws -> Double { try bitmap(content(change)).ink() }
        let full = try ink { $0.input.menuEmptyOpacity = 1; $0.input.menuFooterOpacity = 1 }
        let none = try ink { $0.input.menuEmptyOpacity = 0.1; $0.input.menuFooterOpacity = 0.1 }
        let normal = try ink { _ in }
        #expect(none < normal && normal < full)
        // each opacity moves only its own line
        let footer = try ink { $0.input.menuFooterOpacity = 1 }
        let line = try ink { $0.input.menuEmptyOpacity = 1 }
        #expect(footer > normal && line > normal && footer < full && line < full)
    }

    @Test func theListShowsItsRowsUpToTheSetting() {
        let input = C().input
        #expect(InputMenuView.visibleRows(of: 50, in: input) == 8)
        #expect(InputMenuView.visibleRows(of: 3, in: input) == 3)
    }

    // MARK: The find bar

    @Test func theFindBarsPaddingMarginAndSpacingAreSettings() {
        let find = C().find
        let content = Color.clear.frame(width: 100, height: 20)
        func box(_ change: (inout F) -> Void) -> CGSize {
            var find = find
            change(&find)
            return size(content.modifier(FindBarChrome(find: find)))
        }
        let base = box { _ in }
        #expect(base == CGSize(width: 100 + 12 + 16, height: 20 + 12 + 16), "6 inside and 8 outside, as before")
        #expect(box { $0.padding = 10 } == CGSize(width: base.width + 8, height: base.height + 8))
        #expect(box { $0.margin = 2 } == CGSize(width: base.width - 12, height: base.height - 12))
    }

    @Test func theFindBarsControlsAreSpacedAndSizedBySettings() throws {
        func fitting(_ change: (inout C) -> Void) throws -> CGSize {
            let session = try TerminalSession(configuration: configure(change))
            session.isFindOpen = true
            return size(FindBar(session: session))
        }
        let base = try fitting { _ in }
        #expect(try fitting { $0.find.spacing = 10 }.width - base.width == 12, "three gaps, four points each")
        #expect(try fitting { $0.find.countMinWidth = 76 }.width - base.width == 20)
        #expect(try fitting { $0.find.padding = 10 }.height - base.height == 8)
        #expect(try fitting { $0.find.margin = 12 }.width - base.width == 8)
        let wide = try fitting { $0.find.fieldMinWidth = 200 }
        #expect(wide.width > base.width, "a wider least width widens the bar")
    }

    @Test func theFieldsWidthsStayInOrder() {
        var find = C().find
        #expect(find.fieldWidths.min == 120 && find.fieldWidths.max == 240)
        find.fieldMinWidth = 240
        find.fieldMaxWidth = 120
        #expect(find.fieldWidths.max == 240, "the most is never under the least")
    }

    @Test func eachMaterialIsTheSystemsAndTheyAreAllDifferent() {
        let names = FindMaterial.allCases.map { String(describing: $0.material) }
        #expect(Set(names).count == FindMaterial.allCases.count)
        #expect(String(describing: FindMaterial.regular.material) == String(describing: Material.regularMaterial), "the default is the material it had")
        #expect(FindMaterial.allCases.map(\.rawValue) == ["ultraThin", "thin", "regular", "thick", "ultraThick", "bar"])
    }

    // MARK: The command line

    @Test func theEditorGrowsToTheMostLinesTheSettingSays() {
        #expect(CommandEditor.height(used: 500, line: 17, maxLines: 8) == 136, "as before: 8 lines")
        #expect(CommandEditor.height(used: 500, line: 17, maxLines: 12) == 204)
        #expect(CommandEditor.height(used: 40, line: 17, maxLines: 8) == 40, "a short command is as tall as it is")
        #expect(CommandEditor(session: try! TerminalSession(configuration: C())).maxLines == nil, "the setting decides unless the host says")
    }

    // MARK: Clamping

    @Test func everyViewLookNumberIsClampedAndANonFiniteOneIsTheLowerBound() {
        func check(_ name: String, _ range: ClosedRange<Double>, _ write: (inout C, Double) -> Void, _ read: (C) -> Double) {
            for (given, expected) in [(range.upperBound + 100, range.upperBound), (range.lowerBound - 100, range.lowerBound),
                                      (Double.nan, range.lowerBound), (.infinity, range.lowerBound), (-.infinity, range.lowerBound)] {
                var configuration = C()
                write(&configuration, given)
                #expect(read(configuration.validated()) == expected, "\(name) given \(given)")
            }
            var inside = C()
            write(&inside, range.lowerBound)
            #expect(read(inside.validated()) == range.lowerBound, "\(name) keeps a value inside its range")
        }
        func cg(_ range: ClosedRange<CGFloat>) -> ClosedRange<Double> { Double(range.lowerBound)...Double(range.upperBound) }
        check("chipGap", cg(I.chipGapRange), { $0.input.chipGap = CGFloat($1) }, { Double($0.input.chipGap) })
        check("chipIconGap", cg(I.chipIconGapRange), { $0.input.chipIconGap = CGFloat($1) }, { Double($0.input.chipIconGap) })
        check("chipFontStep", cg(I.chipFontStepRange), { $0.input.chipFontStep = CGFloat($1) }, { Double($0.input.chipFontStep) })
        check("chipPaddingX", cg(I.chipPaddingXRange), { $0.input.chipPaddingX = CGFloat($1) }, { Double($0.input.chipPaddingX) })
        check("chipPaddingY", cg(I.chipPaddingYRange), { $0.input.chipPaddingY = CGFloat($1) }, { Double($0.input.chipPaddingY) })
        check("chipBackgroundOpacity", I.chipBackgroundOpacityRange, { $0.input.chipBackgroundOpacity = $1 }, { $0.input.chipBackgroundOpacity })
        check("chipCornerRadius", cg(I.chipCornerRadiusRange), { $0.input.chipCornerRadius = CGFloat($1) }, { Double($0.input.chipCornerRadius) })
        check("chipBorderOpacity", I.chipBorderOpacityRange, { $0.input.chipBorderOpacity = $1 }, { $0.input.chipBorderOpacity })
        check("chipDimmedOpacity", I.chipDimmedOpacityRange, { $0.input.chipDimmedOpacity = $1 }, { $0.input.chipDimmedOpacity })
        check("menuRowExtra", cg(I.menuRowExtraRange), { $0.input.menuRowExtra = CGFloat($1) }, { Double($0.input.menuRowExtra) })
        check("menuRowGap", cg(I.menuRowGapRange), { $0.input.menuRowGap = CGFloat($1) }, { Double($0.input.menuRowGap) })
        check("menuRowCornerRadius", cg(I.menuRowCornerRadiusRange), { $0.input.menuRowCornerRadius = CGFloat($1) }, { Double($0.input.menuRowCornerRadius) })
        check("menuPaddingX", cg(I.menuPaddingXRange), { $0.input.menuPaddingX = CGFloat($1) }, { Double($0.input.menuPaddingX) })
        check("menuIconGap", cg(I.menuIconGapRange), { $0.input.menuIconGap = CGFloat($1) }, { Double($0.input.menuIconGap) })
        check("menuIconWidth", cg(I.menuIconWidthRange), { $0.input.menuIconWidth = CGFloat($1) }, { Double($0.input.menuIconWidth) })
        check("menuIconOpacity", I.menuOpacityRange, { $0.input.menuIconOpacity = $1 }, { $0.input.menuIconOpacity })
        check("menuIconFontStep", cg(I.menuIconFontStepRange), { $0.input.menuIconFontStep = CGFloat($1) }, { Double($0.input.menuIconFontStep) })
        check("menuTextOpacity", I.menuOpacityRange, { $0.input.menuTextOpacity = $1 }, { $0.input.menuTextOpacity })
        check("menuEmptyOpacity", I.menuOpacityRange, { $0.input.menuEmptyOpacity = $1 }, { $0.input.menuEmptyOpacity })
        check("menuFooterOpacity", I.menuOpacityRange, { $0.input.menuFooterOpacity = $1 }, { $0.input.menuFooterOpacity })
        check("menuFooterFontStep", cg(I.menuFooterFontStepRange), { $0.input.menuFooterFontStep = CGFloat($1) }, { Double($0.input.menuFooterFontStep) })
        check("find.padding", cg(F.paddingRange), { $0.find.padding = CGFloat($1) }, { Double($0.find.padding) })
        check("find.cornerRadius", cg(F.cornerRadiusRange), { $0.find.cornerRadius = CGFloat($1) }, { Double($0.find.cornerRadius) })
        check("find.margin", cg(F.marginRange), { $0.find.margin = CGFloat($1) }, { Double($0.find.margin) })
        check("find.spacing", cg(F.spacingRange), { $0.find.spacing = CGFloat($1) }, { Double($0.find.spacing) })
        check("find.fieldMinWidth", cg(F.fieldMinWidthRange), { $0.find.fieldMinWidth = CGFloat($1) }, { Double($0.find.fieldMinWidth) })
        check("find.fieldMaxWidth", cg(F.fieldMaxWidthRange), { $0.find.fieldMaxWidth = CGFloat($1) }, { Double($0.find.fieldMaxWidth) })
        check("find.countMinWidth", cg(F.countMinWidthRange), { $0.find.countMinWidth = CGFloat($1) }, { Double($0.find.countMinWidth) })
    }

    @Test func theEditorsLineCountIsAWholeNumberInItsRange() {
        for (given, expected) in [(0, 1), (-5, 1), (3, 3), (20, 20), (99, 20)] {
            var configuration = C()
            configuration.input.editorMaxLines = given
            #expect(configuration.validated().input.editorMaxLines == expected, "given \(given)")
        }
    }

    @Test func theLeastTextSizeIsTheLeastFontSize() {
        #expect(I.leastTextSize == C.Appearance.fontSizeRange.lowerBound && I.leastTextSize == 9)
        #expect(I.smallerSize(14, step: 3) == 11)
        #expect(I.smallerSize(10, step: 3) == 9)
    }

    @Test func noDefaultIsChangedByTheClamp() {
        #expect(C().validated() == C())
    }

    @Test func theViewLookRoundTripsAndOldFilesStillRead() throws {
        var configuration = C()
        configuration.input.chipWeight = .bold
        configuration.input.chipGap = 9
        configuration.input.menuFooterFontStep = 1
        configuration.input.editorMaxLines = 12
        configuration.find.material = .ultraThick
        configuration.find.margin = 3
        let decoded = try JSONDecoder().decode(C.self, from: JSONEncoder().encode(configuration))
        #expect(decoded == configuration)
        let old = try JSONDecoder().decode(C.self, from: Data(#"{"input": {"historySize": 5, "chipWeight": "heavy"}, "find": {"margin": "wide", "padding": 2}}"#.utf8))
        #expect(old.input.historySize == 5 && old.input.chipWeight == .regular, "a weight this build does not know keeps the default")
        #expect(old.find.margin == 8 && old.find.padding == 2 && old.find.material == .regular)
        let none = try JSONDecoder().decode(C.self, from: Data("{}".utf8))
        #expect(none == C(), "a file with none of the new keys reads")
    }
}
