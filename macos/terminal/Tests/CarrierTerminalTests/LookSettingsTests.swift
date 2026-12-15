@testable import CarrierTerminal
import AppKit
import Foundation
import Testing

/// Every value that changes how a pane looks is a setting: its default draws as the fixed value it replaced, and a changed value reaches the drawing.
/// The panes are drawn into bitmaps by the renderer the view uses (`GridRenderer.image`) and read back pixel by pixel, in points.
struct LookSettingsTests {
    // MARK: Fixture

    private let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
    private func c(_ command: String) -> String { "\u{1b}]133;C;cmdline_url=\(command)\u{07}" }
    private func d(_ code: Int) -> String { "\u{1b}]133;D;\(code)\u{07}" }

    /// The pane's pixels, read in points.
    struct Probe {
        let width: Int, height: Int, scale: CGFloat
        let bytes: [UInt8]

        init(_ image: CGImage, scale: CGFloat) {
            width = image.width; height = image.height; self.scale = scale
            var data = [UInt8](repeating: 0, count: width * height * 4)
            data.withUnsafeMutableBytes { buffer in
                let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            bytes = data
        }

        func pixel(_ x: Int, _ y: Int) -> RGB {
            let at = (y * width + x) * 4
            return RGB(bytes[at], bytes[at + 1], bytes[at + 2])
        }

        /// The colour at a point of the pane.
        func rgb(_ x: CGFloat, _ y: CGFloat) -> RGB { pixel(Int(x * scale), Int(y * scale)) }

        /// How far the pixels of `rect` (in points) are from `background`, in whole channel steps: what was drawn there, as one number.
        func ink(_ rect: CGRect, over background: RGB) -> Double {
            var total = 0.0
            for y in Int(rect.minY * scale)..<min(Int(rect.maxY * scale), height) {
                for x in Int(rect.minX * scale)..<min(Int(rect.maxX * scale), width) {
                    let p = pixel(x, y)
                    total += abs(Double(p.r) - Double(background.r)) + abs(Double(p.g) - Double(background.g)) + abs(Double(p.b) - Double(background.b))
                }
            }
            return total
        }

        /// The area, in points, that `color` covers inside `rect` over `background`: a line that falls between pixels is smeared over several, this adds it up.
        func area(_ rect: CGRect, of color: RGB, over background: RGB) -> Double {
            ink(rect, over: background) / (abs(Double(color.r) - Double(background.r)) + abs(Double(color.g) - Double(background.g)) + abs(Double(color.b) - Double(background.b))) / Double(scale * scale)
        }

        /// The pixels down the column at `x` points, from `from` to `to` points, that are not `background`: how thick a line across it is, in pixels.
        func run(atX x: CGFloat, from: CGFloat, to: CGFloat, notBackground background: RGB) -> Int {
            (Int(max(from, 0) * scale)..<min(Int(to * scale), height)).filter { pixel(Int(x * scale), $0) != background }.count
        }

        /// The same along a row.
        func run(atY y: CGFloat, from: CGFloat, to: CGFloat, notBackground background: RGB) -> Int {
            (Int(max(from, 0) * scale)..<min(Int(to * scale), width)).filter { pixel($0, Int(y * scale)) != background }.count
        }
    }

    struct Pane {
        let configuration: TerminalConfiguration
        let snapshot: GridSnapshot
        let layout: RowLayout
        let renderer: GridRenderer
        let probe: Probe
        var background: RGB { snapshot.background }
        var left: CGFloat { configuration.appearance.horizontalPadding }
        var top: CGFloat { configuration.appearance.verticalPadding }
        func frame(_ block: Int) -> RowLayout.Block { layout.blocks[block]! }
    }

    /// Draws `output` (what a shell and its hooks would write) as `configuration` says, without a shell.
    private func pane(_ output: String, cols: UInt16 = 40, rows: UInt16 = 12, cursor: Bool = false, focused: Bool = true, hovering: Int? = nil,
                      edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> Pane {
        var configuration = TerminalConfiguration()
        edit(&configuration)
        configuration = configuration.validated()
        let vt = try TerminalEngine(cols: cols, rows: rows)
        vt.apply(configuration)
        // The cursor is a block of ink of its own: hidden unless the test is about it
        vt.feed((cursor ? "" : "\u{1b}[?25l") + output)
        let snapshot = vt.snapshot()
        let renderer = GridRenderer(appearance: configuration.appearance, blocks: configuration.blocks)
        let layout = PaneLayout.make(snapshot, configuration: configuration, renderer: renderer, viewHeight: .infinity,
                                     isAltScreen: false, hiddenFrom: nil, anchored: false)
        let image = try GridRenderer.image(of: snapshot, configuration: configuration, scale: 2, hovering: hovering, focused: focused)
        return Pane(configuration: configuration, snapshot: snapshot, layout: layout, renderer: renderer, probe: Probe(image, scale: 2))
    }

    /// A block that ended well and one that failed, as a shell's hooks would report them.
    private var twoBlocks: String { a + "$ " + b + "ls\r\n" + c("ls") + "uno\r\ndos\r\n" + d(0) + a + "$ " + b + "false\r\n" + c("false") + "tres\r\n" + d(1) }
    private var failing: String { a + "$ " + b + "false\r\n" + c("false") + "tres\r\n" + d(1) }

    private func expect(_ actual: RGB, is expected: RGB, within tolerance: Int = 2, _ what: String) {
        let off = max(abs(Int(actual.r) - Int(expected.r)), abs(Int(actual.g) - Int(expected.g)), abs(Int(actual.b) - Int(expected.b)))
        #expect(off <= tolerance, "\(what): \(actual) is not \(expected)")
    }

    // MARK: Defaults

    @Test func theDefaultsAreTheFixedValuesTheyReplaced() {
        let configuration = TerminalConfiguration()
        let appearance = configuration.appearance, blocks = configuration.blocks
        #expect(appearance.faintOpacity == 0.5 && appearance.cursorThickness == 2 && appearance.unfocusedCursorStroke == 1)
        #expect(appearance.underlineThickness == 1 && appearance.strikethroughThickness == 1 && appearance.thickenFont == false)
        #expect(appearance.searchMatchTint == 0.35 && appearance.searchTextContrast == 4.5)
        #expect(blocks.hover.tint == 0.05 && blocks.hover.borderDarkening == 0.3 && blocks.failureTintOpacity == 0.08)
        #expect(blocks.dividerThickness == 1 && blocks.statusBarGap == 3 && blocks.statusBarInset == 1)
        #expect(blocks.headerFontStep == 2 && blocks.headerGap == 3 && blocks.headerOpacity == 0.5 && blocks.runningRevealDelay == 0.25)
        #expect(blocks.pinnedInset == 6 && blocks.foldedTabWidth == 30 && blocks.foldedTabHeight == 16)
        #expect(blocks.foldedTabCornerRadius == 4 && blocks.foldedTabBorderWidth == 1 && blocks.chevronWidth == 1.5)
        #expect(configuration.input.suggestionOpacity == 0.4 && configuration.input.inactiveOpacity == 0.45)
        #expect(configuration.behavior.bellFlashOpacity == 0.12 && configuration.behavior.bellFlashDuration == 0.15 && configuration.behavior.bellMinInterval == 0.2)
    }

    // MARK: Appearance

    @Test func faintTextIsDrawnAtItsOpacity() throws {
        let faint = "\u{1b}[2mWWWWWW"
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        let full = try pane(faint) { $0.appearance.faintOpacity = 1 }
        let half = try pane(faint)
        let ink = full.probe.ink(rect, over: full.background)
        #expect(ink > 0)
        // Blending is linear in the opacity: the default, 0.5, is half the ink of 1
        #expect(abs(half.probe.ink(rect, over: half.background) / ink - 0.5) < 0.02)
        let tenth = try pane(faint) { $0.appearance.faintOpacity = 0.1 }
        #expect(abs(tenth.probe.ink(rect, over: tenth.background) / ink - 0.1) < 0.02)
    }

    @Test func underlineAndStrikethroughHaveTheirOwnThickness() throws {
        // Three spaces, so the line is all there is in their cells; a strip two cells wide is measured, and its area is the thickness times its width
        func thickness(_ sgr: String, _ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> Double {
            let pane = try pane("\u{1b}[\(sgr)m   ", cols: 10, rows: 3, edit: edit)
            let width = pane.renderer.metrics.width * 2
            let strip = CGRect(x: pane.left, y: pane.top, width: width, height: pane.renderer.metrics.height + 6)
            return pane.probe.area(strip, of: pane.configuration.appearance.theme.foreground, over: pane.background) / width
        }
        let underline = try thickness("4"), strike = try thickness("9")
        let thickUnderline = try thickness("4") { $0.appearance.underlineThickness = 3 }
        let thickStrike = try thickness("9") { $0.appearance.strikethroughThickness = 4 }
        let underlineAlone = try thickness("4") { $0.appearance.strikethroughThickness = 4 }
        #expect(abs(underline - 1) < 0.05 && abs(strike - 1) < 0.05, "a point, as before")
        #expect(abs(thickUnderline - 3) < 0.1 && abs(thickStrike - 4) < 0.1)
        #expect(abs(underlineAlone - 1) < 0.05, "the other one is its own setting")
    }

    @Test func theBarCursorHasItsThickness() throws {
        func width(_ thickness: CGFloat) throws -> Int {
            let pane = try pane("", cols: 10, rows: 3, cursor: true) { $0.appearance.cursorShape = .bar; $0.appearance.cursorThickness = thickness }
            return pane.probe.run(atY: pane.top + pane.renderer.metrics.height / 2, from: pane.left - 2, to: pane.left + 12, notBackground: pane.background)
        }
        #expect(try width(2) == 4, "two points, as before")
        #expect(try width(5) == 10)
    }

    @Test func theUnderlineCursorHasItsThickness() throws {
        func height(_ thickness: CGFloat) throws -> Int {
            let pane = try pane("", cols: 10, rows: 3, cursor: true) { $0.appearance.cursorShape = .underline; $0.appearance.cursorThickness = thickness }
            return pane.probe.run(atX: pane.left + pane.renderer.metrics.width / 2, from: pane.top, to: pane.top + pane.renderer.metrics.height + 4,
                                  notBackground: pane.background)
        }
        #expect(try height(2) == 4)
        #expect(try height(3) == 6)
    }

    @Test func theUnfocusedCursorIsAHollowBlockWithItsStroke() throws {
        func stroke(_ width: CGFloat) throws -> Int {
            let pane = try pane("", cols: 10, rows: 3, cursor: true, focused: false) { $0.appearance.unfocusedCursorStroke = width }
            // along the row through the cursor: its left side, then the empty inside
            let middle: CGFloat = pane.top + pane.renderer.metrics.height / 2
            let end: CGFloat = pane.left + pane.renderer.metrics.width / 2
            return pane.probe.run(atY: middle, from: pane.left - 2, to: end, notBackground: pane.background)
        }
        #expect(try stroke(1) == 2, "one point, as before")
        #expect(try stroke(3) == 6)
    }

    @Test func thickenGrowsTheStrokeOfTheGlyphsByLessThanAPoint() throws {
        let text = "Carrier terminal 0123"
        let rect = CGRect(x: 0, y: 0, width: 400, height: 40)
        let plain = try pane(text)
        let thick = try pane(text) { $0.appearance.thickenFont = true }
        let before = plain.probe.ink(rect, over: plain.background), after = thick.probe.ink(rect, over: thick.background)
        #expect(after > before * 1.1, "more ink: \(before) -> \(after)")
        #expect(after < before * 2, "a thin stroke, not a blur: \(before) -> \(after)")
        // the text grows by under a point (two pixels at scale 2) on each side
        let spread = inkBounds(thick.probe, thick.background), base = inkBounds(plain.probe, plain.background)
        #expect(spread.minX >= base.minX - 2 && spread.maxX <= base.maxX + 2 && spread.minY >= base.minY - 2 && spread.maxY <= base.maxY + 2,
                "\(base) -> \(spread)")
    }

    @Test func thickenDoesNotDarkenFaintText() throws {
        let faint = "\u{1b}[2mWWWWWW"
        let plain = try pane(faint), thick = try pane(faint) { $0.appearance.thickenFont = true }
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        func darkest(_ pane: Pane) -> Int {
            var most = 0
            for y in Int(rect.minY * 2)..<Int(rect.maxY * 2) {
                for x in Int(rect.minX * 2)..<Int(rect.maxX * 2) { most = max(most, Self.distance(pane.probe.pixel(x, y), pane.background)) }
            }
            return most
        }
        let full = Self.distance(pane(foreground: plain), plain.background)
        // half the colour at most: a second layer of the same translucent colour would reach three quarters of it
        #expect(Double(darkest(thick)) <= Double(full) * 0.5 + 6, "\(darkest(thick)) of \(full)")
        #expect(thick.probe.ink(rect, over: thick.background) > plain.probe.ink(rect, over: plain.background), "still thicker")
    }

    private func pane(foreground pane: Pane) -> RGB { pane.snapshot.foreground }

    @Test func thickenLeavesTheHollowCursorsCornersSquare() throws {
        func corner(thicken: Bool) throws -> RGB {
            let pane = try pane("ab", cursor: true, focused: false) { $0.appearance.thickenFont = thicken; $0.appearance.unfocusedCursorStroke = 3 }
            let width = pane.renderer.metrics.width
            return pane.probe.pixel(Int((pane.left + 2 * width).rounded() * 2), Int(pane.top * 2))
        }
        #expect(try corner(thicken: true) == corner(thicken: false), "the cursor's join is the one it had")
        #expect(try corner(thicken: true) == pane("", cursor: true).snapshot.foreground)
    }

    private static func distance(_ a: RGB, _ b: RGB) -> Int { abs(Int(a.r) - Int(b.r)) + abs(Int(a.g) - Int(b.g)) + abs(Int(a.b) - Int(b.b)) }

    /// The box around everything that is not the background, in pixels (the cursor, drawn the same in both, is inside it).
    private func inkBounds(_ probe: Probe, _ background: RGB) -> (minX: Int, maxX: Int, minY: Int, maxY: Int) {
        var box = (minX: Int.max, maxX: -1, minY: Int.max, maxY: -1)
        for y in 0..<probe.height {
            for x in 0..<probe.width where Self.distance(probe.pixel(x, y), background) > 48 {
                box = (min(box.minX, x), max(box.maxX, x), min(box.minY, y), max(box.maxY, y))
            }
        }
        return box
    }

    @Test func thickenReachesBoldTextToo() throws {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 40)
        let plain = try pane("\u{1b}[1mBold")
        let thick = try pane("\u{1b}[1mBold") { $0.appearance.thickenFont = true }
        #expect(thick.probe.ink(rect, over: thick.background) > plain.probe.ink(rect, over: plain.background))
    }

    // MARK: Search

    @Test func aSearchMatchMixesTheYellowByItsTint() throws {
        var configuration = TerminalConfiguration()
        let theme = configuration.appearance.theme
        #expect(configuration.searchColors.match == theme.background.mixed(with: theme.palette[3], by: 0.35), "as before")
        #expect(theme.searchColors.match == configuration.searchColors.match)
        configuration.appearance.searchMatchTint = 0.6
        #expect(configuration.searchColors.match == theme.background.mixed(with: theme.palette[3], by: 0.6))
        configuration.appearance.theme.searchMatch = RGB(1, 2, 3)
        #expect(configuration.searchColors.match == RGB(1, 2, 3), "a colour the theme sets is its own")

        // drawn: the highlight's colour is the tint's, in the corner of the first cell, where no glyph reaches
        let vt = try TerminalEngine(cols: 20, rows: 3)
        vt.apply(TerminalConfiguration())
        vt.feed("\u{1b}[?25lneedle")
        var snapshot = vt.snapshot()
        snapshot.searchMatches = [[0...5], [], []]
        snapshot.searchCurrent = [[], [], []]
        for tint in [0.35, 0.8] {
            var configuration = TerminalConfiguration()
            configuration.appearance.searchMatchTint = tint
            snapshot.searchColors = configuration.searchColors
            let probe = Probe(try GridRenderer.image(of: snapshot, configuration: configuration), scale: 2)
            expect(probe.rgb(configuration.appearance.horizontalPadding + 0.5, configuration.appearance.verticalPadding + 0.5),
                   is: snapshot.background.mixed(with: configuration.appearance.theme.palette[3], by: tint), "tint \(tint)")
        }
    }

    @Test func textOverAHighlightKeepsItsContrastRatio() throws {
        let vt = try TerminalEngine(cols: 20, rows: 3)
        vt.apply(TerminalConfiguration())
        vt.feed("\u{1b}[?25l\u{1b}[38;2;80;80;80mmmmmmm")
        var snapshot = vt.snapshot()
        snapshot.searchMatches = [[0...5], [], []]
        snapshot.searchCurrent = [[], [], []]
        func ink(_ contrast: Double) throws -> Double {
            var configuration = TerminalConfiguration()
            configuration.appearance.searchTextContrast = contrast
            snapshot.searchColors = configuration.searchColors
            let probe = Probe(try GridRenderer.image(of: snapshot, configuration: configuration), scale: 2)
            return probe.ink(CGRect(x: 10, y: 8, width: 60, height: 16), over: snapshot.searchColors.match)
        }
        let low = try ink(1), normal = try ink(4.5), high = try ink(12)
        #expect(low < normal && normal < high, "dark text over the yellow is pushed further from it as the ratio grows: \(low) \(normal) \(high)")
    }

    // MARK: Blocks

    @Test func aFailedBlockWearsItsTint() throws {
        func tint(_ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> RGB {
            let pane = try pane(twoBlocks, edit: edit)
            let frame = pane.frame(1)
            // far from the text, inside the block
            return pane.probe.rgb(pane.left + 250, (frame.contentTop + frame.contentBottom) / 2)
        }
        let reference = try pane(twoBlocks)
        let failed = reference.snapshot.blockColors.failed, background = reference.background
        expect(try tint(), is: background.mixed(with: failed, by: 0.08), "the default is 8 %")
        expect(try tint { $0.blocks.failureTintOpacity = 0.4 }, is: background.mixed(with: failed, by: 0.4), "a stronger tint")
        expect(try tint { $0.blocks.tintFailures = false }, is: background, "off")
    }

    @Test func theHoverFillIsTheForegroundByItsTintAndItsBorderIsDarkerByItsDarkening() throws {
        func hovered(_ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> Pane { try pane(twoBlocks, hovering: 0, edit: edit) }
        let plain = try hovered()
        let theme = plain.configuration.appearance.theme
        let inside = plain.frame(0).bottom - 6
        expect(plain.probe.rgb(plain.left + 250, inside), is: theme.background.mixed(with: theme.foreground, by: 0.05), "5 %, as before")
        let strong = try hovered { $0.blocks.hover.tint = 0.3 }
        expect(strong.probe.rgb(strong.left + 250, inside), is: theme.background.mixed(with: theme.foreground, by: 0.3), "a stronger hover")

        // the border: the hairline at the card's left edge, where no divider is
        let bordered = try hovered { $0.blocks.hover.border = true }
        expect(bordered.probe.rgb(0.25, inside), is: bordered.configuration.hoverColor.darkened(by: 0.3), "30 % darker, as before")
        let darker = try hovered { $0.blocks.hover.border = true; $0.blocks.hover.borderDarkening = 0.8 }
        expect(darker.probe.rgb(0.25, inside), is: darker.configuration.hoverColor.darkened(by: 0.8), "darker still")
    }

    @Test func theDividerHasItsThickness() throws {
        func thickness(_ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> Int {
            let pane = try pane(twoBlocks, edit: edit)
            let top = pane.frame(0).top
            return pane.probe.run(atX: 2, from: top - 2, to: top + 6, notBackground: pane.background)
        }
        #expect(try thickness() == 2, "one point, as before")
        #expect(try thickness { $0.blocks.dividerThickness = 3 } == 6)
        #expect(try thickness { $0.blocks.showDividers = false } == 0)
    }

    @Test func theStatusBarIsOffTheTextByItsGapAndInsetFromTheContent() throws {
        func bar(_ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> (columns: [Int], rows: Int, pane: Pane) {
            let pane = try pane(failing, edit: edit)
            let frame = pane.frame(0)
            let color = pane.snapshot.blockColors.failed
            let y = Int((frame.contentTop + frame.contentBottom) / 2 * 2)
            let columns = (0..<Int(pane.left * 2)).filter { pane.probe.pixel($0, y) == color }
            let x = pane.left - pane.configuration.blocks.statusBarGap - pane.configuration.blocks.statusBarWidth / 2
            let rows = (Int((frame.contentTop - 4) * 2)..<Int((frame.contentBottom + 4) * 2)).filter { pane.probe.pixel(Int(x * 2), $0) == color }.count
            return (columns, rows, pane)
        }
        let plain = try bar()
        // the bar ends `gap` points before the first column: 3, as before
        #expect(plain.columns.last! + 1 == Int((plain.pane.left - 3) * 2))
        #expect(plain.columns.count == Int(plain.pane.configuration.blocks.statusBarWidth * 2))
        let far = try bar { $0.blocks.statusBarGap = 6 }
        #expect(far.columns.last! + 1 == Int((far.pane.left - 6) * 2))
        // vertically it stops `inset` points short of the content's edges: three more points off each end, two pixels each
        let inset = try bar { $0.blocks.statusBarInset = 4 }
        #expect(plain.rows - inset.rows == 12, "\(plain.rows) -> \(inset.rows)")
    }

    @Test func theHeaderLineHasItsFontStepAndGap() throws {
        let plain = try pane(twoBlocks)
        let line = try #require(plain.frame(0).headerLine), commandTop = try #require(plain.frame(0).commandTop)
        #expect(commandTop - line.upperBound == 3, "the gap is 3, as before")
        let wide = try pane(twoBlocks) { $0.blocks.headerGap = 9 }
        let wideLine = try #require(wide.frame(0).headerLine), wideTop = try #require(wide.frame(0).commandTop)
        #expect(wideTop - wideLine.upperBound == 9)
        let small = try pane(twoBlocks) { $0.blocks.headerFontStep = 6 }, big = try pane(twoBlocks) { $0.blocks.headerFontStep = 0 }
        #expect(small.renderer.headerLineHeight < plain.renderer.headerLineHeight && plain.renderer.headerLineHeight < big.renderer.headerLineHeight,
                "a bigger step is a smaller header line")
        #expect(abs(big.renderer.headerLineHeight - big.renderer.metrics.height) <= 1, "step 0 is the terminal's own size")
    }

    @Test func theHeaderTextIsDrawnAtItsOpacity() throws {
        func ink(_ opacity: Double) throws -> Double {
            let pane = try pane(twoBlocks) { $0.blocks.headerOpacity = opacity }
            let line = try #require(pane.frame(0).headerLine)
            return pane.probe.ink(CGRect(x: 0, y: line.lowerBound, width: 400, height: line.upperBound - line.lowerBound), over: pane.background)
        }
        let full = try ink(1)
        #expect(full > 0, "the header says something")
        #expect(abs(try ink(0.5) / full - 0.5) < 0.03, "0.5 is the default, as before")
        #expect(abs(try ink(0.2) / full - 0.2) < 0.03)
    }

    // MARK: The pinned command

    /// A block whose header scrolled away, so the pane pins it; drawn by the renderer over its layout.
    private func pinnedPane(folded: Bool, _ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> (Pane, PinnedCommand) {
        var configuration = TerminalConfiguration()
        edit(&configuration)
        configuration = configuration.validated()
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed(a + "$ " + b + "seq 1 100\r\n" + c("seq 1 100") + (1...100).map(String.init).joined(separator: "\r\n"))
        var snapshot = vt.snapshot()
        snapshot.blocks = [BlockSpan(block: CommandBlock(id: 0, command: "seq 1 100", startedAt: Date()), top: -30, bottom: 9, outputTop: -29)]
        let renderer = GridRenderer(appearance: configuration.appearance, blocks: configuration.blocks)
        let size = CGSize(width: CGFloat(snapshot.cols) * renderer.metrics.width + 2 * configuration.appearance.horizontalPadding, height: 300)
        let layout = PaneLayout.make(snapshot, configuration: configuration, renderer: renderer, viewHeight: size.height, isAltScreen: false, hiddenFrom: nil)
        let pinned = try #require(PaneLayout.pinned(snapshot, layout: layout, configuration: configuration, renderer: renderer, width: size.width,
                                                    isAltScreen: false, isFolded: folded))
        let scale: CGFloat = 2
        let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: size.height * scale)
        ctx.scaleBy(x: scale, y: -scale)
        ctx.setFillColor(snapshot.background.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        renderer.draw(snapshot, in: ctx, originX: configuration.appearance.horizontalPadding, layout: layout, canvas: size, blocks: configuration.blocks,
                      headers: [:], pinned: pinned, paddingTop: configuration.appearance.verticalPadding, cursorOn: false, focused: true)
        let pane = Pane(configuration: configuration, snapshot: snapshot, layout: layout, renderer: renderer, probe: Probe(ctx.makeImage()!, scale: scale))
        return (pane, pinned)
    }

    @Test func thePinnedBarHasItsInsetAndItsDividerItsThickness() throws {
        let (plain, bar) = try pinnedPane(folded: false)
        let text = plain.renderer.headerLineHeight + plain.renderer.header.gap + plain.renderer.metrics.height
        #expect(bar.rect.height == plain.top + 6 * 2 + text, "the inset is 6, as before")
        #expect(bar.controls?.minY == plain.top + 6)
        let (roomy, taller) = try pinnedPane(folded: false) { $0.blocks.pinnedInset = 12 }
        #expect(taller.rect.height == roomy.top + 24 + text)
        #expect(taller.controls?.minY == roomy.top + 12)
        // the divider under the bar, on a column with no text
        func divider(_ pane: Pane, _ bar: PinnedCommand) -> Int {
            pane.probe.run(atX: pane.left + 280, from: bar.rect.maxY - 6, to: bar.rect.maxY, notBackground: pane.background)
        }
        #expect(divider(plain, bar) == 2, "one point, as before")
        let (heavy, heavyBar) = try pinnedPane(folded: false) { $0.blocks.dividerThickness = 4 }
        #expect(divider(heavy, heavyBar) == 8)
    }

    @Test func theFoldedTabHasItsSizeCornerBorderAndChevron() throws {
        let (plain, tab) = try pinnedPane(folded: true)
        #expect(tab.rect.size == CGSize(width: 30, height: 16), "as before")
        let (_, bigTab) = try pinnedPane(folded: true) { $0.blocks.foldedTabWidth = 50; $0.blocks.foldedTabHeight = 24 }
        #expect(bigTab.rect.size == CGSize(width: 50, height: 24) && bigTab.rect.maxX == tab.rect.maxX)
        // the border: the area along the tab's left edge (the top one is cut by the pane's own top), divided by the length it covers
        func border(_ edit: (inout TerminalConfiguration) -> Void) throws -> Double {
            let (pane, tab) = try pinnedPane(folded: true, edit)
            let strip = CGRect(x: tab.rect.minX - 4, y: tab.rect.minY + 6, width: 8, height: tab.rect.height - 12)
            let color = pane.background.mixed(with: pane.snapshot.foreground, by: 0.12)
            return pane.probe.area(strip, of: color, over: pane.background) / strip.height
        }
        let usual = try border { _ in }, wide = try border { $0.blocks.foldedTabBorderWidth = 3 }, none = try border { $0.blocks.foldedTabBorderWidth = 0 }
        #expect(abs(usual - 1) < 0.1, "a point, as before")
        #expect(abs(wide - 3) < 0.2)
        #expect(none < 0.01, "none")
        // the corner: a rounder tab leaves the corner pixel the pane's own
        func corner(_ radius: CGFloat) throws -> RGB {
            let (pane, tab) = try pinnedPane(folded: true) { $0.blocks.foldedTabCornerRadius = radius }
            return pane.probe.pixel(Int(tab.rect.minX * 2) + 1, Int(tab.rect.minY * 2) + 1)
        }
        #expect(try corner(0) != plain.background, "square: the corner is the border's")
        #expect(try corner(10) == plain.background, "round: the corner is the pane's")
        // the chevron: its ink grows with its stroke
        func chevron(_ width: CGFloat) throws -> Double {
            let (pane, tab) = try pinnedPane(folded: true) { $0.blocks.chevronWidth = width }
            return pane.probe.ink(tab.rect.insetBy(dx: 6, dy: 4), over: pane.snapshot.background)
        }
        let thin = try chevron(0.5), normal = try chevron(1.5), thick = try chevron(3)
        #expect(thin < normal && normal < thick, "\(thin) \(normal) \(thick)")
    }

    // MARK: The running reveal, the bell, the editor

    @MainActor
    @Test func aRunningBlockShowsAfterItsDelay() async throws {
        var configuration = TerminalConfiguration()
        configuration.blocks.runningRevealDelay = 2
        let slow = try TerminalSession(configuration: configuration)
        slow.engine.feed(a + b + "sleep 5\r\n" + c("sleep"))
        configuration.blocks.runningRevealDelay = 0
        let eager = try TerminalSession(configuration: configuration)
        eager.engine.feed(a + b + "sleep 5\r\n" + c("sleep"))
        // the bound only says how long a failure waits
        for _ in 0..<6000 where eager.showsRunning == false { try await Task.sleep(for: .milliseconds(10)) }
        #expect(eager.showsRunning, "no delay: it shows at once")
        #expect(slow.showsRunning == false, "fed first, and still inside its two seconds when the eager one showed")
    }

    @MainActor
    @Test func bellsCloserThanTheMinimumIntervalAreOne() throws {
        func rings(interval: Double) throws -> Int {
            var configuration = TerminalConfiguration()
            configuration.behavior.bellMinInterval = interval
            let session = try TerminalSession(configuration: configuration)
            let view = TerminalView(session: session)
            var rung = 0
            view.onBell = { rung += 1 }
            session.engine.feed("\u{07}")
            session.onOutput()
            session.engine.feed("\u{07}")
            session.onOutput()
            return rung
        }
        #expect(try rings(interval: 0.2) == 1, "the default: close bells are one")
        #expect(try rings(interval: 0) == 2, "none: every bell rings")
    }

    @Test func theVisualBellFadesFromItsOpacityOverItsDuration() {
        var behavior = TerminalConfiguration.Behavior()
        #expect(TerminalView.flashAlpha(behavior, elapsed: 0, fades: true) == 0.12, "as before")
        #expect(abs(TerminalView.flashAlpha(behavior, elapsed: 0.075, fades: true) - 0.06) < 0.0001)
        #expect(TerminalView.flashAlpha(behavior, elapsed: 0.15, fades: true) == 0)
        #expect(TerminalView.flashAlpha(behavior, elapsed: 0.1, fades: false) == 0.12, "Reduce Motion: still")
        behavior.bellFlashOpacity = 0.4
        behavior.bellFlashDuration = 0.5
        #expect(TerminalView.flashAlpha(behavior, elapsed: 0, fades: true) == 0.4)
        #expect(abs(TerminalView.flashAlpha(behavior, elapsed: 0.25, fades: true) - 0.2) < 0.0001)
    }

    @Test func theSuggestionIsTheTextAtItsOpacity() {
        var input = TerminalConfiguration.Input()
        #expect(CommandEditor.suggestionInk(.white, input).alphaComponent == 0.4, "as before")
        input.suggestionOpacity = 0.9
        #expect(abs(CommandEditor.suggestionInk(.white, input).alphaComponent - 0.9) < 0.0001)
    }

    @Test func theEditorIsDimmedToItsOpacityOnlyWhileACommandRuns() {
        var input = TerminalConfiguration.Input()
        #expect(CommandEditor.editorAlpha(input, isActive: false, showsRunning: true) == 0.45, "as before")
        #expect(CommandEditor.editorAlpha(input, isActive: true, showsRunning: true) == 1)
        #expect(CommandEditor.editorAlpha(input, isActive: false, showsRunning: false) == 1, "a quick command leaves it as it was")
        input.inactiveOpacity = 0.8
        #expect(CommandEditor.editorAlpha(input, isActive: false, showsRunning: true) == 0.8)
    }

    @MainActor
    @Test func theSuggestionAndTheStrokeReachTheEditor() throws {
        var configuration = TerminalConfiguration()
        configuration.input.suggestionOpacity = 0.9
        configuration.appearance.thickenFont = true
        let session = try TerminalSession(configuration: configuration)
        let scroll = NSScrollView()
        let text = CommandTextView()
        text.session = session
        scroll.documentView = text
        text.show("ls")
        text.thicken(NSColor.white)
        let stroke = text.textStorage?.attribute(.strokeWidth, at: 0, effectiveRange: nil) as? Double
        #expect(stroke == -FixedStyle.thickenStroke, "the text already there is thickened")
        text.thicken(nil)
        #expect(text.textStorage?.attribute(.strokeWidth, at: 0, effectiveRange: nil) == nil, "and thin again")
    }

    // MARK: Clamping and keys

    @Test func everyNewNumberIsClampedAndANonFiniteOneIsTheLowerBound() {
        typealias C = TerminalConfiguration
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
        typealias A = C.Appearance
        typealias B = C.Blocks
        check("faintOpacity", A.faintOpacityRange, { $0.appearance.faintOpacity = $1 }, { $0.appearance.faintOpacity })
        check("cursorThickness", cg(A.cursorThicknessRange), { $0.appearance.cursorThickness = CGFloat($1) }, { Double($0.appearance.cursorThickness) })
        check("unfocusedCursorStroke", cg(A.unfocusedCursorStrokeRange), { $0.appearance.unfocusedCursorStroke = CGFloat($1) }, { Double($0.appearance.unfocusedCursorStroke) })
        check("underlineThickness", cg(A.decorationThicknessRange), { $0.appearance.underlineThickness = CGFloat($1) }, { Double($0.appearance.underlineThickness) })
        check("strikethroughThickness", cg(A.decorationThicknessRange), { $0.appearance.strikethroughThickness = CGFloat($1) }, { Double($0.appearance.strikethroughThickness) })
        check("searchMatchTint", A.searchMatchTintRange, { $0.appearance.searchMatchTint = $1 }, { $0.appearance.searchMatchTint })
        check("searchTextContrast", A.searchTextContrastRange, { $0.appearance.searchTextContrast = $1 }, { $0.appearance.searchTextContrast })
        check("hover.tint", BlockHover.tintRange, { $0.blocks.hover.tint = $1 }, { $0.blocks.hover.tint })
        check("hover.borderDarkening", BlockHover.borderDarkeningRange, { $0.blocks.hover.borderDarkening = $1 }, { $0.blocks.hover.borderDarkening })
        check("failureTintOpacity", B.failureTintOpacityRange, { $0.blocks.failureTintOpacity = $1 }, { $0.blocks.failureTintOpacity })
        check("dividerThickness", cg(B.dividerThicknessRange), { $0.blocks.dividerThickness = CGFloat($1) }, { Double($0.blocks.dividerThickness) })
        check("statusBarGap", cg(B.statusBarGapRange), { $0.blocks.statusBarGap = CGFloat($1) }, { Double($0.blocks.statusBarGap) })
        check("statusBarInset", cg(B.statusBarInsetRange), { $0.blocks.statusBarInset = CGFloat($1) }, { Double($0.blocks.statusBarInset) })
        check("headerFontStep", cg(B.headerFontStepRange), { $0.blocks.headerFontStep = CGFloat($1) }, { Double($0.blocks.headerFontStep) })
        check("headerGap", cg(B.headerGapRange), { $0.blocks.headerGap = CGFloat($1) }, { Double($0.blocks.headerGap) })
        check("headerOpacity", B.headerOpacityRange, { $0.blocks.headerOpacity = $1 }, { $0.blocks.headerOpacity })
        check("runningRevealDelay", B.runningRevealDelayRange, { $0.blocks.runningRevealDelay = $1 }, { $0.blocks.runningRevealDelay })
        check("pinnedInset", cg(B.pinnedInsetRange), { $0.blocks.pinnedInset = CGFloat($1) }, { Double($0.blocks.pinnedInset) })
        check("foldedTabWidth", cg(B.foldedTabWidthRange), { $0.blocks.foldedTabWidth = CGFloat($1) }, { Double($0.blocks.foldedTabWidth) })
        check("foldedTabHeight", cg(B.foldedTabHeightRange), { $0.blocks.foldedTabHeight = CGFloat($1) }, { Double($0.blocks.foldedTabHeight) })
        check("foldedTabCornerRadius", cg(B.foldedTabCornerRadiusRange), { $0.blocks.foldedTabCornerRadius = CGFloat($1) }, { Double($0.blocks.foldedTabCornerRadius) })
        check("foldedTabBorderWidth", cg(B.foldedTabBorderWidthRange), { $0.blocks.foldedTabBorderWidth = CGFloat($1) }, { Double($0.blocks.foldedTabBorderWidth) })
        check("chevronWidth", cg(B.chevronWidthRange), { $0.blocks.chevronWidth = CGFloat($1) }, { Double($0.blocks.chevronWidth) })
        check("suggestionOpacity", C.Input.opacityRange, { $0.input.suggestionOpacity = $1 }, { $0.input.suggestionOpacity })
        check("inactiveOpacity", C.Input.opacityRange, { $0.input.inactiveOpacity = $1 }, { $0.input.inactiveOpacity })
        check("bellFlashOpacity", C.Behavior.bellFlashOpacityRange, { $0.behavior.bellFlashOpacity = $1 }, { $0.behavior.bellFlashOpacity })
        check("bellFlashDuration", C.Behavior.bellFlashDurationRange, { $0.behavior.bellFlashDuration = $1 }, { $0.behavior.bellFlashDuration })
        check("bellMinInterval", C.Behavior.bellMinIntervalRange, { $0.behavior.bellMinInterval = $1 }, { $0.behavior.bellMinInterval })
    }

    @Test func noDefaultIsChangedByTheClamp() {
        #expect(TerminalConfiguration().validated() == TerminalConfiguration())
    }

    @Test func theNewSettingsAreReadTolerantlyAndRoundTrip() throws {
        var configuration = TerminalConfiguration()
        configuration.appearance.thickenFont = true
        configuration.appearance.cursorThickness = 4
        configuration.blocks.chevronWidth = 2.5
        configuration.blocks.hover.tint = 0.2
        configuration.input.suggestionOpacity = 0.7
        configuration.behavior.bellMinInterval = 0.5
        let decoded = try JSONDecoder().decode(TerminalConfiguration.self, from: JSONEncoder().encode(configuration))
        #expect(decoded == configuration)
        let old = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(#"{"blocks": {"spacing": 2, "chevronWidth": "wide"}}"#.utf8))
        #expect(old.blocks.spacing == 2 && old.blocks.chevronWidth == 1.5 && old.appearance.thickenFont == false, "a file with none of the new keys, or a bad one, reads")
    }
}
