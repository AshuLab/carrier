import AppKit
import CarrierCore
import SwiftUI

/// Who had the keyboard when the palette opened: a terminal pane, or the message box. Anything else gets nothing back.
enum PaletteReturn: Equatable {
    case pane(UUID)
    case messageBox(PillTextView)

    var pane: UUID? {
        if case .pane(let id) = self { return id }
        return nil
    }
}

extension PanelView {
    func openPalette() {
        if let pane = terminalStore.focusedPaneId() {
            paletteReturn = .pane(pane)
        } else if let box = NSApp.keyWindow?.firstResponder as? PillTextView {
            paletteReturn = .messageBox(box)
        } else {
            paletteReturn = nil
        }
        model.shell.paletteOpen = true
    }

    /// The palette's field lets go of the keyboard now, not when SwiftUI removes it, so an action that looks for the pane or the box with the keyboard does not find a text field.
    /// The message box takes it back directly: a request through the shell would be overwritten by the action the row runs in the same turn.
    func closePalette() {
        model.shell.paletteOpen = false
        quickOpenShown = false
        NSApp.keyWindow?.makeFirstResponder(nil)
        switch paletteReturn {
        case .pane(let id): terminalStore.focus(paneId: id)
        case .messageBox(let box): box.window?.makeFirstResponder(box)
        case nil: break
        }
        paletteReturn = nil
    }
}
