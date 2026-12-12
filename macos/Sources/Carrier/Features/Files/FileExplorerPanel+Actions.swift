import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// What the panel does for the person beyond reading: the context menu of a row of the tree, and the word that says it was done (docs/macos/files.md).
extension FileExplorerPanel {
    /// What a row's menu offers: Attach (a file, not a folder) and Copy path; and, for a session of This Mac, Show in Finder and Open with the system's app (`rowWaysOut`).
    func menu(for row: FileTreeRow) -> [[FileTree.Action]] {
        guard row.selectable else { return [] }
        var isFolder = false
        if case .folder = row.kind { isFolder = true }
        let ways = model.waysOut(of: row)
        var first: [FileTree.Action] = []
        if isFolder == false { first.append(.init(Copy.explorerMenuAttach()) { attach(row.path) }) }
        first.append(.init(Copy.explorerMenuCopyPath()) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(row.path, forType: .string)
            say(Copy.explorerPathCopied())
        })
        var second: [FileTree.Action] = []
        if let url = ways.finder { second.append(.init(Copy.chatShowInFinder()) { NSWorkspace.shared.activateFileViewerSelecting([url]) }) }
        // asked again as it is pressed: the file may not be what it was when the menu was drawn
        if let url = ways.open { second.append(.init(Copy.explorerOpenWithSystem()) { if fileClick(url, command: true) == .open { NSWorkspace.shared.open(url) } }) }
        return [first, second].filter { $0.isEmpty == false }
    }

    private func attach(_ path: String) {
        if model.attach(path: path) { say(Copy.explorerLineAttached()) } else { NSLog("Carrier: %@ could not be attached: the session's message box is not open", path) }
    }

    /// Floats `words` over the panel for a moment, and tells VoiceOver, which does not read what appears.
    func say(_ words: String) {
        let id = UUID()
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) { toast = Said(id: id, words: words) }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.high])
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast?.id == id { withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) { toast = nil } }
        }
    }
}

/// A word the panel floats for a moment.
struct Said: Equatable {
    let id: UUID
    let words: String
}
