import AppKit
import SwiftUI

/// Whether the keyboard is in the open file's preview, which is what decides where ⌘F goes: the find bar of the file when it is, and the sidebar's search everywhere else.
/// The preview lays an invisible view of its own under its content (`PreviewAnchor`); the keyboard is in the preview when the window's first responder is that view or one drawn inside its frame
/// (the find field, the text being selected). A click in the preview that left the keyboard somewhere else, in the message box, takes it (`claim`).
@MainActor enum PreviewFocus {
    fileprivate static weak var anchor: PreviewAnchorView?

    /// ⌘F: opens the find bar when the keyboard is in the preview and there is text to search; false leaves the key to the sidebar's search.
    static func find() -> Bool {
        guard let anchor, anchor.hasKeyboard else { return false }
        return anchor.onFind()
    }

    /// A click in the preview.
    static func claim() {
        guard let anchor, let window = anchor.window, window.isKeyWindow, anchor.hasKeyboard == false else { return }
        window.makeFirstResponder(anchor)
    }

    /// Esc in the find field: the field goes away, so the keyboard goes to the preview's anchor even though the field is inside the preview.
    static func takeFromField() {
        guard let anchor, let window = anchor.window, window.isKeyWindow else { return }
        window.makeFirstResponder(anchor)
    }
}

/// The view under the preview's content. It takes the keyboard when the preview is clicked and draws nothing.
struct PreviewAnchor: NSViewRepresentable {
    let onFind: () -> Bool

    func makeNSView(context: Context) -> PreviewAnchorView {
        let view = PreviewAnchorView()
        view.onFind = onFind
        PreviewFocus.anchor = view
        return view
    }

    func updateNSView(_ view: PreviewAnchorView, context: Context) {
        view.onFind = onFind
        PreviewFocus.anchor = view
    }

    static func dismantleNSView(_ view: PreviewAnchorView, coordinator: ()) {
        if PreviewFocus.anchor === view { PreviewFocus.anchor = nil }
    }
}

final class PreviewAnchorView: NSView {
    var onFind: () -> Bool = { false }

    override var acceptsFirstResponder: Bool { true }
    override var focusRingType: NSFocusRingType {
        get { .none }
        set {}
    }

    var hasKeyboard: Bool {
        guard let window, window.isKeyWindow, let responder = window.firstResponder as? NSView else { return false }
        if responder === self { return true }
        // a view that holds the whole preview (the window's own) is the keyboard being nowhere in particular
        let mine = convert(bounds, to: nil)
        let theirs = responder.convert(responder.bounds, to: nil)
        return theirs.intersects(mine) && theirs.contains(mine) == false
    }
}
