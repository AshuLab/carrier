#if os(macOS) // macOS only: it drags the window (`NSView`)
import AppKit
import CarrierCore
import SwiftUI

/// Makes what it is behind a place to drag the window by and to double-click as a title bar: a click-drag moves the window, a double click does what the Mac's setting for
/// the title bar says (`TitlebarAction`: zoom, minimize or nothing). Put it as the background of a row that has buttons in it: the buttons, drawn above, still get their clicks.
/// It takes the first click of a window that is not the key one too, as a title bar does.
private struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            guard event.clickCount == 2 else { return window.performDrag(with: event) }
            // the global default, which `UserDefaults` reads only through the standard domain's search list
            let setting = CFPreferencesCopyAppValue("AppleActionOnDoubleClick" as CFString, kCFPreferencesAnyApplication) as? String
            switch TitlebarAction(setting: setting) {
            case .zoom: window.performZoom(nil)
            case .minimize: window.performMiniaturize(nil)
            case .nothing: break
            }
        }
    }
}

extension View {
    /// The row is the window's title bar to the hand: drag it to move the window, double-click it as the Mac is set to.
    public func windowDragArea() -> some View { background(WindowDragArea()) }
}
#endif
