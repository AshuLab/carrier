import CarrierCore
import CarrierUI
import SwiftUI

/// What the preview draws for a folder: its entries as a list, or the state that says why not (docs/macos/files.md).
struct FolderPreviewView: View {
    let model: FileExplorerModel
    let path: String
    let state: FolderPreview

    var body: some View {
        switch state {
        case .loading:
            EmptyStateView(loading: Copy.explorerLoadingTitle(), line: Copy.explorerLoadingLine())
        case .missing:
            EmptyStateView(icon: .folderQuestion, title: Copy.explorerGoneTitle(), line: Copy.explorerMissingLine())
        case .problem(let problem):
            // alone, never beside an empty state
            FilesProblemView(problem: problem, alone: true)
        case .listing(let listing):
            self.listing(listing)
        }
    }

    @ViewBuilder private func listing(_ listing: SessionFolder) -> some View {
        if listing.entries.isEmpty {
            if listing.hidden > 0 {
                SectionNotice(icon: .eyeOff, text: Copy.explorerAllGenerated(), buttons: [.init(Copy.explorerShowGenerated()) { Task { await model.setShowGenerated(true) } }], compact: true)
                    .padding(Tokens.Space.s14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                let name = path.isEmpty ? (model.root?.name ?? "") : (path as NSString).lastPathComponent
                EmptyStateView(icon: .folder, title: Copy.explorerEmptyTitle(), line: Copy.explorerFolderEmptyLine(name: name))
            }
        } else {
            VStack(spacing: Tokens.Space.none) {
                if let problem = model.fileProblem { FilesProblemView(problem: problem) }
                FileList(entries: listing.entries) { entry in Task { await model.open(entry, in: path) } }
                if listing.truncated {
                    SectionNotice(icon: .info, text: Copy.explorerCut(count: listing.entries.count), buttons: [], compact: true).padding(Tokens.Space.s10)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            // another folder starts at its top
            .id(path)
        }
    }
}

/// A Markdown file as the chat draws an agent's message, in a scroll of its own.
struct MarkdownFileView: View {
    let text: String

    var body: some View {
        ScrollView {
            MarkdownView(text: text).padding(Tokens.Space.s14).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
