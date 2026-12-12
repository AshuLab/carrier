import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The lines selected in the open file: the bar that floats at the foot of the text with what can be done to them (docs/macos/files.md).
extension FilePreviewView {
    @ViewBuilder var selectionBar: some View {
        if let lines = model.selectedLines {
            FloatingActionBar(
                title: lines.count == 1 ? Copy.explorerLinesOne(line: lines.first) : Copy.explorerLinesMany(count: lines.count, first: lines.first, last: lines.last),
                name: Copy.explorerLinesSelected(),
                actions: [.init(Copy.explorerLineCopy()) { copyLines(lines.count) }, .init(Copy.explorerLineAttach()) { attachLines() }],
                closeName: Copy.explorerLineClear()
            ) { model.clearSelection() }
            .padding(.bottom, Tokens.Space.s16)
            .transition(.opacity)
        }
    }

    /// Attaches the selection to the message as `path:36-38` and lets go of it.
    func attachLines() {
        if model.attachSelection() { say(Copy.explorerLineAttached()) } else { NSLog("Carrier: the lines of %@ could not be attached: the session's message box is not open", path) }
    }

    private func copyLines(_ count: Int) {
        guard let text = model.selectedText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        say(Copy.explorerLinesCopied(count: count))
    }
}
