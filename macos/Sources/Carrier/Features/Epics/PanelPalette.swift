import AppKit
import CarrierCore
import SwiftUI

/// Who had the keyboard when the palette opened: a terminal pane, or the message box. Anything else gets nothing back.
enum PaletteReturn: Equatable {
    case pane(UUID)
    case messageBox
}

extension PanelView {
    func openPalette() {
        if let pane = terminalStore.focusedPaneId() {
            paletteReturn = .pane(pane)
        } else if NSApp.keyWindow?.firstResponder is PillTextView {
            paletteReturn = .messageBox
        } else {
            paletteReturn = nil
        }
        model.shell.paletteOpen = true
    }

    func closePalette() {
        model.shell.paletteOpen = false
        switch paletteReturn {
        case .pane(let id): terminalStore.focus(paneId: id)
        case .messageBox: model.shell.perform(.conversation(.focusBox))
        case nil: break
        }
        paletteReturn = nil
    }
}
