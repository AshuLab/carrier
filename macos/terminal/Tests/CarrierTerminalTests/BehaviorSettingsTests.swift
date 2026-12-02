@testable import CarrierTerminal
import AppKit
import CoreText
import Foundation
import Testing

/// How the mouse, the wheel, double click, the rows, bold text, the selection and the lists behave is set by the configuration:
/// each default is what a pane did before the setting existed, and a changed value reaches the behaviour.
@MainActor
struct BehaviorSettingsTests {
    private let geometry = GridGeometry(viewSize: CGSize(width: 400, height: 200), cellWidth: 10, cellHeight: 20,
                                        paddingLeft: 0, paddingTop: 0, cols: 40, rows: 10)

    private func engine(_ edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> TerminalEngine {
        var configuration = TerminalConfiguration()
        edit(&configuration)
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.apply(configuration.validated())
        vt.feed("\u{1b}[?25l")
        return vt
    }

    // MARK: Defaults and ranges

    @Test func theDefaultsAreWhatThePaneDidBefore() {
        let configuration = TerminalConfiguration()
        #expect(configuration.behavior.programsUseMouse && configuration.behavior.scrollSpeed == 1)
        #expect(configuration.behavior.wordSeparators == WordSeparators.defaultText)
        #expect(configuration.appearance.lineHeight == 1 && configuration.appearance.boldAsBright == false)
        #expect(configuration.appearance.theme.selectionText == nil)
        #expect(configuration.input.historyMenuMatches == 200 && configuration.input.completionLimit == 200)
        #expect(configuration.input.menuRows == 8 && configuration.input.historyFileMaxBytes == 4_000_000)
    }

    @Test func numbersAreClampedToTheirRangesAndNonFiniteOnesTakeTheLowerBound() {
        func valid(_ edit: (inout TerminalConfiguration) -> Void) -> TerminalConfiguration {
            var configuration = TerminalConfiguration()
            edit(&configuration)
            return configuration.validated()
        }
        typealias A = TerminalConfiguration.Appearance
        typealias B = TerminalConfiguration.Behavior
        typealias I = TerminalConfiguration.Input
        #expect(A.lineHeightRange == 1...1.6 && B.scrollSpeedRange == 0.25...4)
        for (value, expected) in [(0.2, 1.0), (1.3, 1.3), (9.0, 1.6), (.nan, 1.0), (.infinity, 1.0), (-.infinity, 1.0)] {
            #expect(valid { $0.appearance.lineHeight = value }.appearance.lineHeight == expected, "line height \(value)")
        }
        for (value, expected) in [(0.0, 0.25), (0.5, 0.5), (10.0, 4.0), (.nan, 0.25), (.infinity, 0.25), (-.infinity, 0.25)] {
            #expect(valid { $0.behavior.scrollSpeed = value }.behavior.scrollSpeed == expected, "scroll speed \(value)")
        }
        let limits: [(WritableKeyPath<TerminalConfiguration.Input, Int>, ClosedRange<Int>)] = [
            (\.historyMenuMatches, I.historyMenuMatchesRange), (\.completionLimit, I.completionLimitRange),
            (\.menuRows, I.menuRowsRange), (\.historyFileMaxBytes, I.historyFileMaxBytesRange),
        ]
        for (key, range) in limits {
            #expect(valid { $0.input[keyPath: key] = Int.min }.input[keyPath: key] == range.lowerBound)
            #expect(valid { $0.input[keyPath: key] = Int.max }.input[keyPath: key] == range.upperBound)
            #expect(valid { $0.input[keyPath: key] = range.lowerBound + 1 }.input[keyPath: key] == range.lowerBound + 1)
        }
        // today's values are inside the ranges, as the defaults
        #expect(I.historyMenuMatchesRange.contains(200) && I.completionLimitRange.contains(200))
        #expect(I.menuRowsRange.contains(8) && I.historyFileMaxBytesRange.contains(4_000_000))
    }

    @Test func aSavedFileReadsTheNewKeysAndAnOldOneKeepsTheDefaults() throws {
        var configuration = TerminalConfiguration()
        configuration.behavior.programsUseMouse = false
        configuration.behavior.scrollSpeed = 2
        configuration.behavior.wordSeparators = "/."
        configuration.appearance.lineHeight = 1.4
        configuration.appearance.boldAsBright = true
        configuration.appearance.theme.selectionText = RGB(1, 2, 3)
        configuration.input.menuRows = 5
        let back = try JSONDecoder().decode(TerminalConfiguration.self, from: JSONEncoder().encode(configuration))
        #expect(back == configuration)
        let old = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(#"{"behavior": {"bell": "visual"}, "appearance": {"lineHeight": "tall"}}"#.utf8))
        #expect(old.behavior.programsUseMouse && old.behavior.scrollSpeed == 1 && old.appearance.lineHeight == 1)
    }

    // MARK: Mouse

    @Test func aProgramThatAsksForTheMouseGetsItUnlessTheSettingIsOff() throws {
        let on = try engine(), off = try engine { $0.behavior.programsUseMouse = false }
        for vt in [on, off] { vt.feed("\u{1b}[?1000h") }
        #expect(on.programReadsMouse && on.wheelRoute == .program)
        #expect(off.isMouseTracking, "the program still asked")
        #expect(off.programReadsMouse == false && off.wheelRoute == .scrollback, "the wheel scrolls the terminal")
        for vt in [on, off] { vt.feed("\u{1b}[?1049h") }
        #expect(on.wheelRoute == .program)
        #expect(off.wheelRoute == .arrows, "a full-screen program without the mouse: the wheel is the arrows, as for less")
    }

    @Test func turningTheMouseBackOnGivesItToTheProgramAgain() throws {
        let vt = try engine { $0.behavior.programsUseMouse = false }
        vt.feed("\u{1b}[?1000h")
        #expect(vt.programReadsMouse == false)
        vt.apply(TerminalConfiguration())
        #expect(vt.programReadsMouse)
    }

    // MARK: Scroll speed

    @Test func theWheelScrollsByTheSpeedAndKeepsWhatIsLeftOver() {
        var wheel = WheelRows()
        #expect(wheel.take(lines: 3, speed: 1) == 3, "as before")
        #expect(wheel.take(lines: 3, speed: 2) == 6)
        #expect(wheel.take(lines: 3, speed: 4) == 12)
        #expect(wheel.take(lines: -3, speed: 0.5) == -1, "-1.5 rows: one now, half left over")
        #expect(wheel.take(lines: -1, speed: 0.5) == -1, "-0.5 and the half left over make another")
        var slow = WheelRows()
        #expect((0..<4).map { _ in slow.take(lines: 1, speed: 0.25) } == [0, 0, 0, 1], "a quarter speed: one row for four lines")
    }

    @Test func theSpeedReachesTheScrollback() throws {
        let vt = try TerminalEngine(cols: 40, rows: 5)
        vt.feed((1...100).map(String.init).joined(separator: "\r\n"))
        let bottom = vt.scrollPosition.offset
        var wheel = WheelRows()
        // up, as the view does: the wheel's rows, negated
        vt.scroll(rows: -wheel.take(lines: 3, speed: 1))
        #expect(vt.scrollPosition.offset == bottom - 3)
        vt.scroll(rows: -wheel.take(lines: 3, speed: 4))
        #expect(vt.scrollPosition.offset == bottom - 3 - 12)
    }

    // MARK: Word separators

    private func doubleClick(_ vt: TerminalEngine, column: Int) {
        let point = CGPoint(x: column * 10 + 5, y: 5)
        vt.selectionPress(at: point, geometry: geometry, time: 1, repeatInterval: 0.5)
        vt.selectionRelease(at: point, geometry: geometry)
        vt.selectionPress(at: point, geometry: geometry, time: 1.1, repeatInterval: 0.5)
    }

    private func word(_ line: String, at column: Int, separators: String? = nil) throws -> String? {
        let vt = try engine { if let separators { $0.behavior.wordSeparators = separators } }
        vt.feed(line)
        doubleClick(vt, column: column)
        return vt.selectedText
    }

    @Test func theDefaultSeparatorsSelectAsTheLibraryDoes() throws {
        // an engine that was never configured has the library's own rule
        var characters = (0x21...0x7E).compactMap(Unicode.Scalar.init)
        characters += [0x2502, 0x2022, 0xAB, 0x2014].compactMap(Unicode.Scalar.init)
        var separators = ""
        for scalar in characters {
            let line = "ab\(Character(scalar))cd"
            let library = try TerminalEngine(cols: 40, rows: 10)
            library.feed("\u{1b}[?25l" + line)
            let configured = try engine()
            configured.feed(line)
            for column in [0, 2, 4] {
                doubleClick(library, column: column)
                doubleClick(configured, column: column)
                #expect(configured.selectedText == library.selectedText, "\(Character(scalar)) at \(column)")
            }
            library.clearSelection()
            doubleClick(library, column: 0)
            if library.selectedText == "ab" { separators.append(Character(scalar)) }
        }
        #expect(Set(separators) == Set(WordSeparators.defaultText), "the default text is exactly what ends a word: \(separators)")
    }

    @Test func aCustomSetChangesWhereTheWordEnds() throws {
        #expect(try word("usr/local/bin", at: 5) == "usr/local/bin", "the default does not end a word at a slash")
        #expect(try word("usr/local/bin", at: 5, separators: "/") == "local")
        #expect(try word("file.name.txt", at: 6, separators: WordSeparators.defaultText + ".") == "name")
        #expect(try word("a-b c", at: 0, separators: "-") == "a")
        #expect(try word("a,b;c", at: 0) == "a", "a comma ends a word by default")
        #expect(try word("a,b;c", at: 0, separators: "/") == "a,b;c", "and not when it is not listed")
    }

    @Test func anEmptySetEndsWordsAtBlanksOnly() throws {
        #expect(try word("hola mundo", at: 7, separators: "") == "mundo")
        #expect(try word("hola\tmundo", at: 9, separators: "") == "mundo", "a tab too")
        #expect(try word("git:(main)$ x", at: 1, separators: "") == "git:(main)$")
        #expect(WordSeparators.codepoints("") == [0, 9, 32], "never empty: the library would take its own set")
    }

    @Test func aRepeatedOrOddCharacterCountsOnce() throws {
        #expect(WordSeparators.normalized("//..//") == "/.")
        #expect(WordSeparators.normalized("a b\tc\n") == "abc", "blanks and control characters are dropped: blanks always end a word")
        #expect(WordSeparators.normalized("│é│é") == "│é")
        #expect(WordSeparators.normalized(String(repeating: "x", count: 100)) == "x")
        let many = String((0x100..<0x200).compactMap(Unicode.Scalar.init).map(Character.init))
        #expect(WordSeparators.normalized(many).unicodeScalars.count == WordSeparators.maxCount, "at most 64 scalars, the first ones")
        #expect(WordSeparators.normalized(many) == String(many.prefix(WordSeparators.maxCount)))
        #expect(try word("usr/local", at: 5, separators: "////") == "local")
        var configuration = TerminalConfiguration()
        configuration.behavior.wordSeparators = " //\t"
        #expect(configuration.validated().behavior.wordSeparators == "/")
    }

    @Test func theRuleWorksOnUnicodeScalarsNotOnCharacters() {
        let decomposed = "e\u{301}"
        #expect(decomposed.count == 1 && WordSeparators.normalized(decomposed).unicodeScalars.map(\.value) == [0x65, 0x301], "a combining sequence yields its scalars")
        let marks = "e" + String(String.UnicodeScalarView((0x300..<0x370).compactMap(Unicode.Scalar.init)))
        #expect(marks.count == 1, "one character of 113 scalars")
        #expect(WordSeparators.normalized(marks).unicodeScalars.count == WordSeparators.maxCount, "the cap counts scalars")
    }

    @Test func aChangeOfSeparatorsReachesTheEngineAlreadyRunning() throws {
        let vt = try engine()
        vt.feed("usr/local")
        doubleClick(vt, column: 5)
        #expect(vt.selectedText == "usr/local")
        var configuration = TerminalConfiguration()
        configuration.behavior.wordSeparators = "/"
        vt.apply(configuration)
        vt.clearSelection()
        doubleClick(vt, column: 5)
        #expect(vt.selectedText == "local")
    }

    // MARK: Bold as bright

    @Test func boldTextInTheFirstEightColoursIsBrightOnlyWhenAsked() throws {
        let text = "\u{1b}[1;31mR\u{1b}[0m \u{1b}[31mr\u{1b}[1;91mB\u{1b}[1;38;2;10;20;30mT\u{1b}[0m\u{1b}[1mD\u{1b}[0m\u{1b}[1;38;5;2mP"
        func colors(_ asked: Bool) throws -> [RGB?] {
            let vt = try engine { $0.appearance.boldAsBright = asked }
            vt.feed(text)
            let row = vt.snapshot().rows[0]
            return [row[0], row[2], row[3], row[4], row[5], row[6]].map(\.fg)
        }
        let palette = TerminalTheme.dark.palette
        #expect(try colors(false) == [palette[1], palette[1], palette[9], RGB(10, 20, 30), nil, palette[2]], "as before")
        #expect(try colors(true) == [palette[9], palette[1], palette[9], RGB(10, 20, 30), nil, palette[10]],
                "bold red is bright red; not bold, already bright, RGB and the default colour stay")
    }

    @Test func theBrightColourComesFromTheThemesPalette() throws {
        var configuration = TerminalConfiguration()
        configuration.appearance.boldAsBright = true
        configuration.appearance.theme.palette[9] = RGB(200, 100, 50)
        let vt = try TerminalEngine(cols: 20, rows: 3)
        vt.apply(configuration)
        vt.feed("\u{1b}[1;31mR")
        #expect(vt.snapshot().rows[0][0].fg == RGB(200, 100, 50))
    }

    // MARK: Selection text colour

    private func render(_ vt: TerminalEngine, _ configuration: TerminalConfiguration) throws -> LookSettingsTests.Probe {
        LookSettingsTests.Probe(try GridRenderer.image(of: vt.snapshot(), configuration: configuration.validated()), scale: 2)
    }

    /// How many pixels of the picture are within a few steps of `color`.
    private func pixels(_ probe: LookSettingsTests.Probe, near color: RGB) -> Int {
        var count = 0
        for y in 0..<probe.height {
            for x in 0..<probe.width {
                let p = probe.pixel(x, y)
                if abs(Int(p.r) - Int(color.r)) + abs(Int(p.g) - Int(color.g)) + abs(Int(p.b) - Int(color.b)) < 12 { count += 1 }
            }
        }
        return count
    }

    @Test func theSelectedTextTakesItsColourWhenOneIsSet() throws {
        let pink = RGB(255, 0, 255)
        func inks(_ color: RGB?, selected: Bool) throws -> (selection: Int, fullyPink: Bool) {
            var configuration = TerminalConfiguration()
            configuration.appearance.theme.selectionText = color
            let vt = try TerminalEngine(cols: 20, rows: 3)
            vt.apply(configuration)
            vt.feed("\u{1b}[?25lWWWW WWWW\u{1b}[4munder")
            if selected { vt.selectAll() }
            let probe = try render(vt, configuration)
            return (pixels(probe, near: pink), color != nil)
        }
        #expect(try inks(nil, selected: true).selection == 0, "no colour: the text keeps its own")
        #expect(try inks(pink, selected: false).selection == 0, "nothing selected: nothing changes")
        #expect(try inks(pink, selected: true).selection > 100, "selected text is drawn in it")
    }

    @Test func onlyTheSelectedRunTakesTheColour() throws {
        let pink = RGB(255, 0, 255)
        var configuration = TerminalConfiguration()
        configuration.appearance.theme.selectionText = pink
        let vt = try TerminalEngine(cols: 20, rows: 3)
        vt.apply(configuration)
        vt.feed("\u{1b}[?25lWWWWWWWWWW")
        var snapshot = vt.snapshot()
        snapshot.selections[0] = 5...9
        let probe = LookSettingsTests.Probe(try GridRenderer.image(of: snapshot, configuration: configuration), scale: 2)
        let renderer = GridRenderer(appearance: configuration.appearance)
        let left = configuration.appearance.horizontalPadding, width = renderer.metrics.width, top = configuration.appearance.verticalPadding
        func pink(_ columns: Range<Int>) -> Double {
            probe.area(CGRect(x: left + CGFloat(columns.lowerBound) * width, y: top, width: CGFloat(columns.count) * width, height: renderer.metrics.height),
                       of: RGB(255, 0, 255), over: snapshot.selectionColor)
        }
        #expect(probe.ink(CGRect(x: left, y: top, width: 5 * width, height: renderer.metrics.height), over: snapshot.background) > 0)
        #expect(self.pixelsIn(probe, CGRect(x: left, y: top, width: 5 * width, height: renderer.metrics.height), near: RGB(255, 0, 255)) == 0)
        #expect(self.pixelsIn(probe, CGRect(x: left + 5 * width, y: top, width: 5 * width, height: renderer.metrics.height), near: RGB(255, 0, 255)) > 50)
    }

    private func pixelsIn(_ probe: LookSettingsTests.Probe, _ rect: CGRect, near color: RGB) -> Int {
        var count = 0
        for y in Int(rect.minY * probe.scale)..<Int(rect.maxY * probe.scale) {
            for x in Int(rect.minX * probe.scale)..<Int(rect.maxX * probe.scale) {
                let p = probe.pixel(x, y)
                if abs(Int(p.r) - Int(color.r)) + abs(Int(p.g) - Int(color.g)) + abs(Int(p.b) - Int(color.b)) < 12 { count += 1 }
            }
        }
        return count
    }

    // MARK: Line height

    private func metrics(_ lineHeight: Double) -> CellMetrics {
        var appearance = TerminalConfiguration.Appearance()
        appearance.lineHeight = lineHeight
        return GridRenderer(appearance: appearance.self).metrics
    }

    @Test func theRowIsTheFontsLineTimesTheMultiplierWithTheTextInTheMiddle() {
        let font = TerminalConfiguration.Appearance().resolvedFont() as CTFont
        let natural = ceil(CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font))
        let one = metrics(1)
        #expect(one.height == natural && one.topInset == 0 && one.baseline == one.ascent, "1 is the font's own line, as before")
        for multiplier in [1.1, 1.25, 1.5, 1.6] {
            let tall = metrics(multiplier)
            let expected: CGFloat = ceil(natural * CGFloat(multiplier))
            #expect(tall.height == expected, "\(multiplier)")
            #expect(tall.width == one.width && tall.ascent == one.ascent)
            #expect(tall.topInset == ((tall.height - natural) / 2).rounded(.down) && tall.height - natural - tall.topInset >= tall.topInset,
                    "half above, the rest below")
            #expect(tall.baseline == tall.topInset + tall.ascent)
        }
    }

    @Test func aClickLandsOnTheRowUnderItWhateverTheRowHeight() {
        for multiplier in [1.0, 1.25, 1.6] {
            let height = metrics(multiplier).height
            let layout = RowLayout.plain(rows: 6, rowHeight: height, paddingTop: 8)
            let grid = GridGeometry(viewSize: CGSize(width: 400, height: 400), cellWidth: 10, cellHeight: height,
                                    paddingLeft: 10, paddingTop: 8, cols: 40, rows: 6)
            for row in 0..<6 {
                for fraction in [0.05, 0.5, 0.95] {
                    let point = CGPoint(x: 20, y: 8 + (CGFloat(row) + fraction) * height)
                    #expect(grid.cell(at: layout.ungapped(point, paddingTop: 8)).y == UInt32(row), "row \(row) at \(fraction) of \(height)")
                }
            }
        }
    }

    private func probe(_ vt: TerminalEngine, lineHeight: Double, focused: Bool = true, edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> (LookSettingsTests.Probe, CellMetrics) {
        var configuration = TerminalConfiguration()
        configuration.appearance.lineHeight = lineHeight
        edit(&configuration)
        return (try render(vt, configuration), GridRenderer(appearance: configuration.appearance).metrics)
    }

    /// The first and last row of pixels, in points from the first row's top, that differ from the background.
    private func inkSpan(_ probe: LookSettingsTests.Probe, _ background: RGB, top: CGFloat) -> ClosedRange<CGFloat>? {
        let rows = (0..<probe.height).filter { y in (0..<probe.width).contains { probe.pixel($0, y) != background } }
        guard let first = rows.first, let last = rows.last else { return nil }
        return (CGFloat(first) / probe.scale - top)...(CGFloat(last + 1) / probe.scale - top)
    }

    @Test func theTextSitsInTheMiddleOfATallerRow() throws {
        let config = TerminalConfiguration()
        func span(_ lineHeight: Double) throws -> ClosedRange<CGFloat>? {
            let vt = try engine()
            vt.feed("HHHH")
            let (picture, _) = try probe(vt, lineHeight: lineHeight)
            // the picture is only as tall as its rows: the ink between the padding above and below
            return inkSpan(picture, vt.snapshot().background, top: config.appearance.verticalPadding)
        }
        let plain = try #require(try span(1)), tall = try #require(try span(1.6))
        let shift = metrics(1.6).topInset
        #expect(abs((tall.lowerBound - plain.lowerBound) - shift) <= 0.5, "moved down by the room above it: \(plain) -> \(tall)")
        #expect(abs(tall.upperBound - tall.lowerBound - (plain.upperBound - plain.lowerBound)) <= 0.5, "the same glyphs")
    }

    @Test func theCursorTheSelectionAndTheBlocksTakeTheWholeRow() throws {
        let rowHeight = metrics(1.5).height, natural = metrics(1).height
        let pad = TerminalConfiguration().appearance
        // the block cursor over the first cell
        let withCursor = try TerminalEngine(cols: 20, rows: 3)
        withCursor.apply(TerminalConfiguration())
        let (cursorPicture, _) = try probe(withCursor, lineHeight: 1.5)
        let column = Int((pad.horizontalPadding + 2) * 2)
        let height = (0..<cursorPicture.height).filter { cursorPicture.pixel(column, $0) == withCursor.snapshot().cursorColor ?? withCursor.snapshot().foreground }.count
        #expect(CGFloat(height) / 2 == rowHeight, "the cursor is as tall as the row: \(height) px for \(rowHeight) pt (the font's is \(natural))")

        // a selection
        let selected = try engine()
        selected.feed("HHHH")
        selected.selectAll()
        let (selectionPicture, _) = try probe(selected, lineHeight: 1.5)
        let background = selected.snapshot().background
        let selectedRows = (0..<selectionPicture.height).filter { selectionPicture.pixel(Int((pad.horizontalPadding + 0.5) * 2), $0) != background }.count
        #expect(CGFloat(selectedRows) / 2 == rowHeight, "the selection fills the row")
    }

    @Test func aBlockAndItsStatusBarFollowTheRowHeight() throws {
        let osc = { (code: String) in "\u{1b}]133;\(code)\u{07}" }
        let output = osc("A") + "$ " + osc("B") + "ls\r\n" + osc("C;cmdline_url=ls") + "uno\r\ndos\r\n" + osc("D;1")
        func block(_ lineHeight: Double) throws -> (content: CGFloat, row: CGFloat) {
            var configuration = TerminalConfiguration()
            configuration.appearance.lineHeight = lineHeight
            let vt = try TerminalEngine(cols: 40, rows: 12)
            vt.apply(configuration)
            vt.feed("\u{1b}[?25l" + output)
            let snapshot = vt.snapshot()
            let renderer = GridRenderer(appearance: configuration.appearance, blocks: configuration.blocks)
            let layout = PaneLayout.make(snapshot, configuration: configuration, renderer: renderer, viewHeight: .infinity,
                                         isAltScreen: false, hiddenFrom: nil, anchored: false)
            let first = try #require(snapshot.blocks.first)
            let frame = try #require(layout.blocks[first.block.id])
            return (frame.contentBottom - frame.contentTop, renderer.metrics.height)
        }
        let plain = try block(1), tall = try block(1.5)
        // the block's content is its command row and output rows (each one row taller) and its paddings (as before)
        let rows = (tall.content - plain.content) / (tall.row - plain.row)
        #expect(rows >= 3 && rows == rows.rounded(), "the command and two lines of output are each a taller row: \(rows)")
    }

    @Test func theCommandLineKeepsTheGridsRhythm() throws {
        let session = try TerminalSession(configuration: TerminalConfiguration())
        let font = session.configuration.appearance.resolvedFont()
        let natural = CommandEditor.naturalLineHeight(font)
        #expect(CommandEditor.lineStyle(font, TerminalConfiguration.Appearance()).style == nil, "1: the editor as it was")
        for multiplier in [1.25, 1.6] {
            var configuration = TerminalConfiguration()
            configuration.appearance.lineHeight = multiplier
            session.configuration = configuration
            let editor = CommandEditor(session: session)
            let text = CommandTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
            text.session = session
            text.textContainerInset = .zero
            text.textContainer?.lineFragmentPadding = 0
            editor.apply(to: text)
            text.isEditable = true  // the session has no shell here, so no prompt: the editor is not active
            text.show("one\ntwo")
            let manager = try #require(text.layoutManager), container = try #require(text.textContainer)
            manager.ensureLayout(for: container)
            let row = metrics(multiplier).height
            #expect(manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height == row, "a line of the editor is a row of the grid")
            #expect(manager.usedRect(for: container).height == 2 * row)
            let inset = metrics(multiplier).topInset
            #expect(manager.location(forGlyphAt: 0).y == ceil(font.ascender) + inset, "the text sits where the grid's does: \(natural) in a row of \(row)")
        }
    }

    // MARK: The lists

    @Test func completionsStopAtTheLimit() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for number in 1...30 { try Data().write(to: root.appendingPathComponent("file\(number)")) }
        func count(_ limit: Int?) -> Int {
            var request = Completer.Request(line: "cat file", directory: root.path, path: nil, home: root.path)
            if let limit { request.limit = limit }
            return Completer.complete(request).items.count
        }
        #expect(count(nil) == 30, "the default limit is far above this")
        #expect(count(12) == 12)
        #expect(Completer.Request(line: "", directory: nil, path: nil).limit == 200)
    }

    @Test func theHistoryListStopsAtItsLimit() throws {
        let session = try TerminalSession(configuration: TerminalConfiguration())
        session.history.prepend((1...500).map { "command \($0)" })
        #expect(session.historyMatches().count == 200, "as before")
        session.inputText = "command 4"
        #expect(session.historyMatches().count == 111, "every match when they fit: 4, 40-49, 400-499 and the rest")
        session.inputText = ""
        var configuration = session.configuration
        configuration.input.historyMenuMatches = 30
        session.configuration = configuration
        #expect(session.historyMatches().count == 30)
        #expect(session.historyMatches().first?.display == "command 500", "the newest first")
    }

    @Test func theMenuShowsAsManyRowsAsAreSetBeforeItScrolls() {
        var input = TerminalConfiguration.Input()
        #expect(InputMenuView.visibleRows(of: 100, in: input) == 8, "as before")
        #expect(InputMenuView.visibleRows(of: 3, in: input) == 3)
        input.menuRows = 14
        #expect(InputMenuView.visibleRows(of: 100, in: input) == 14)
    }
}
