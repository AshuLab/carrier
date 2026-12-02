@testable import CarrierTerminal
import CoreGraphics
import GhosttyVt
import Testing

/// Mouse reporting, the wheel's route and selection, with a 10×20 pt cell and no padding.
struct PointerTests {
    private let geometry = GridGeometry(viewSize: CGSize(width: 400, height: 200), cellWidth: 10, cellHeight: 20,
                                        paddingLeft: 0, paddingTop: 0, cols: 40, rows: 10)

    @Test func theWheelGoesWhereTheProgramWantsIt() {
        #expect(TerminalEngine.wheelRoute(mouseTracking: false, altScreen: false, alternateScroll: true) == .scrollback)
        #expect(TerminalEngine.wheelRoute(mouseTracking: false, altScreen: true, alternateScroll: true) == .arrows)
        #expect(TerminalEngine.wheelRoute(mouseTracking: false, altScreen: true, alternateScroll: false) == .scrollback)
        #expect(TerminalEngine.wheelRoute(mouseTracking: true, altScreen: true, alternateScroll: true) == .program)
    }

    @Test func lessWithoutMouseScrollsWithArrows() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        #expect(vt.wheelRoute == .scrollback)
        vt.feed("\u{1b}[?1049h")
        #expect(vt.wheelRoute == .arrows)
        vt.feed("\u{1b}[?1000h")
        #expect(vt.wheelRoute == .program)
    }

    @Test func aClickReachesAProgramThatAskedForTheMouse() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        #expect(vt.mouseBytes(GHOSTTY_MOUSE_ACTION_PRESS, button: GHOSTTY_MOUSE_BUTTON_LEFT, mods: 0,
                              at: CGPoint(x: 25, y: 25), geometry: geometry, anyButtonPressed: true).isEmpty)
        vt.feed("\u{1b}[?1000h\u{1b}[?1006h")
        let press = vt.mouseBytes(GHOSTTY_MOUSE_ACTION_PRESS, button: GHOSTTY_MOUSE_BUTTON_LEFT, mods: 0,
                                  at: CGPoint(x: 25, y: 25), geometry: geometry, anyButtonPressed: true)
        #expect(String(decoding: press, as: UTF8.self) == "\u{1b}[<0;3;2M")
    }

    @Test func draggingSelectsAndCopiesTheText() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed("hola mundo\r\nchau")
        vt.selectionPress(at: CGPoint(x: 1, y: 5), geometry: geometry, time: 1, repeatInterval: 0.5)
        #expect(vt.hasSelection == false)
        vt.selectionDrag(to: CGPoint(x: 39, y: 5), geometry: geometry)
        vt.selectionRelease(at: CGPoint(x: 39, y: 5), geometry: geometry)
        #expect(vt.selectedText == "hola")
        #expect(vt.snapshot().selections[0] == 0...3)
    }

    @Test func aDoubleClickSelectsTheWord() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed("hola mundo")
        let onMundo = CGPoint(x: 72, y: 5)
        vt.selectionPress(at: onMundo, geometry: geometry, time: 1, repeatInterval: 0.5)
        vt.selectionRelease(at: onMundo, geometry: geometry)
        vt.selectionPress(at: onMundo, geometry: geometry, time: 1.1, repeatInterval: 0.5)
        #expect(vt.selectedText == "mundo")
    }

    @Test func selectAllAndClear() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed("uno\r\ndos")
        vt.selectAll()
        #expect(vt.selectedText == "uno\ndos")
        vt.clearSelection()
        #expect(vt.selectedText == nil)
    }
}
