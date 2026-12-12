import AppKit
import CarrierCore
import SwiftUI

/// The keys held down in a click on a file the agent named.
struct FileLinkClick {
    let option: Bool
    let command: Bool
}

/// What a click on a file the agent named does (`fileLinkAction`): inside the session's folder it opens the panel at the file, and where Finder is wanted, on This Mac, it shows it there.
@MainActor func performFileLink(_ name: String, _ click: FileLinkClick, explorer: FileExplorerModel, host: String, folder: String?, animated: Bool) {
    guard let link = explorer.links.found[name],
        let action = fileLinkAction(link, host: host, folder: folder, option: click.option, command: click.command)
    else { return }
    switch action {
    case .explorer(let path, let line, let isFolder):
        // the panel slides in as the Files button makes it
        withAnimation(animated ? .smooth(duration: 0.25) : nil) { explorer.isOpen = true }
        Task { await explorer.reveal(path, line: line, folder: isFolder) }
    case .reveal(let url):
        NSWorkspace.shared.activateFileViewerSelecting([url])
    case .open(let url):
        NSWorkspace.shared.open(url)
    }
}
