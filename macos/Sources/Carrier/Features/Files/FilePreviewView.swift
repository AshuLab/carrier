import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The preview of the item picked in the tree: a file's text with line numbers and colours, a Markdown file drawn, an image, a folder's entries, or why a file is not drawn
/// and what can be done (docs/macos/files.md). Its breadcrumbs say where the item is.
struct FilePreviewView: View {
    let model: FileExplorerModel
    let path: String
    /// The preview has the panel to itself, and its button goes back to the tree.
    let narrow: Bool
    /// Says a word for a moment: that the lines were attached or copied.
    let say: (String) -> Void

    @FocusState private var finding: Bool
    /// The path whose content was just copied: its button says so for a moment.
    @State private var copied: String?

    private var name: String { (path as NSString).lastPathComponent }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            header
            if model.hasChangesTab { tabs } else { SettingsDivider() }
            if model.showsFileChanged { fileChanged }
            if model.find.isOpen, model.copyableText != nil { findBar }
            Group {
                if model.shownTab == .changes { FileChangesView(model: model, path: path) } else { content }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background { PreviewAnchor { model.openFind() } }
        .simultaneousGesture(TapGesture().onEnded { PreviewFocus.claim() })
    }

    /// Find in the file: it goes between the tabs and the text, and Esc closes it and keeps the keyboard in the preview.
    private var findBar: some View {
        VStack(spacing: Tokens.Space.none) {
            FindBar(
                placeholder: Copy.explorerFindIn(name: name), query: Bindable(model.find).query, count: model.find.countText(), hasMatches: model.find.matches.isEmpty == false,
                focus: $finding, previous: { model.find.step(-1) }, next: { model.find.step(1) },
                close: {
                    model.find.close()
                    // the find field is inside the preview, so `claim` would see the keyboard as already held and do nothing; this moves it to the preview before the field is gone
                    PreviewFocus.takeFromField()
                }
            )
            .task(id: model.find.asked) { finding = true }
            SettingsDivider()
        }
    }

    /// A changed file has its text and its changes; a deleted one opens on its changes.
    private var tabs: some View {
        UnderlineTabs(
            items: [.init(id: FilePreviewTab.file, title: Copy.explorerTabFile()), .init(id: .changes, title: Copy.explorerTabChanges())],
            selection: Binding(get: { model.shownTab }, set: { next in Task { await model.selectTab(next) } })
        )
        .padding(.horizontal, Tokens.Space.s10)
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.explorerTabs())
    }

    /// The open file's content changed under the person; the notice names no one.
    private var fileChanged: some View {
        NoticeCard(symbol: .info, tint: .blue, title: Copy.explorerFileChangedTitle()) {
            Button(Copy.explorerFileChangedDismiss()) { model.dismissFileChanged() }.buttonStyle(CarrierButtonStyle(.ghost, tint: .primary))
            Button(Copy.explorerFileChangedView()) { Task { await model.viewFileChanges() } }.buttonStyle(CarrierButtonStyle(.tinted))
        }
        .padding(Tokens.Space.s10)
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.s8) {
            if narrow { IconButton(icon: .chevronLeft, name: Copy.explorerBackToTree()) { model.closeFile() } }
            IconButton(icon: .arrowLeft, name: Copy.explorerGoBack(), enabled: model.canGoBack) { Task { await model.goBack() } }
            IconButton(icon: .arrowRight, name: Copy.explorerGoForward(), enabled: model.canGoForward) { Task { await model.goForward() } }
            if path.isEmpty { Glyph(.folder, size: 15).foregroundStyle(.secondary).frame(width: 16).accessibilityHidden(true) } else {
                FileIconView(path: model.previewsFolder ? path + "/" : path, size: 16).frame(width: 16).accessibilityHidden(true)
            }
            Breadcrumb(crumbs: breadcrumbs(path: path, root: model.root?.name ?? "")) { crumb in Task { await model.goToFolder(crumb.path) } }
            Spacer(minLength: Tokens.Space.none)
            if let text = model.copyableText {
                let cut = model.file?.cut == true
                IconButton(icon: copied == path ? .check : .copy, name: copied == path ? Copy.pieceCopied() : cut ? Copy.explorerCopyContentCut() : Copy.explorerCopyContent()) { copy(text) }
                IconButton(icon: .search, name: Copy.explorerFind(), shortcut: "⌘F", pressed: model.find.isOpen) { model.openFind() }
            }
            if narrow == false { IconButton(icon: .close, name: Copy.explorerCloseFile()) { model.closeFile() } }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .frame(minHeight: 36)
    }

    /// Puts the text on the pasteboard and says so: the button shows a check for a moment, and VoiceOver is told.
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = path
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: Copy.pieceCopied(), .priority: NSAccessibilityPriorityLevel.high])
        let copying = path
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copied == copying { copied = nil }
        }
    }

    @ViewBuilder private var content: some View {
        if let folder = model.folderPreview {
            FolderPreviewView(model: model, path: path, state: folder)
        } else if let file = model.file, file.state == .text {
            VStack(spacing: Tokens.Space.none) {
                if let problem = model.fileProblem { FilesProblemView(problem: problem, file: true) }
                if file.cut == true { SectionNotice(icon: .info, text: Copy.explorerFileCut(), buttons: [], compact: true).padding(Tokens.Space.s10) }
                if isMarkdownFile(path) { markdownTabs }
                if isMarkdownFile(path), model.showsSource == false {
                    MarkdownFileView(text: file.text ?? "").id(path)
                } else {
                    CodeView(
                        lines: model.lines, monospace: MonospaceStyle.shared.settings, focus: model.focus, matches: model.find.matches, current: model.find.current,
                        selection: model.selectedLines, select: { model.selectLine($0, extending: $1) }, move: { model.moveSelection($0, extending: $1) },
                        clear: { model.clearSelection() }, confirm: attachLines
                    )
                    .accessibilityLabel(name)
                    .overlay(alignment: .bottom) { selectionBar }
                    // another file starts at its top
                    .id(path)
                }
            }
        } else if let file = model.file, file.state == .image, let image = model.image {
            VStack(spacing: Tokens.Space.none) {
                if let problem = model.fileProblem { FilesProblemView(problem: problem, file: true) }
                ImagePreview(image: image, name: name).id(path)
            }
        } else if let problem = model.fileProblem {
            // alone, never beside an empty state: where the file would be
            FilesProblemView(problem: problem, file: true, alone: true)
        } else if let file = model.file {
            withheld(file)
        } else {
            EmptyStateView(loading: Copy.explorerFileLoadingTitle(), line: Copy.explorerFileLoadingLine())
        }
    }

    /// A Markdown file is drawn, or shown as the text it is.
    private var markdownTabs: some View {
        UnderlineTabs(
            items: [.init(id: false, title: Copy.explorerViewPreview()), .init(id: true, title: Copy.explorerViewSource())],
            selection: Binding(get: { model.showsSource }, set: { model.showsSource = $0 })
        )
        .padding(.horizontal, Tokens.Space.s12).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func withheld(_ file: SessionFile) -> some View {
        let ways = model.waysOut
        let finder = ways.finder.map { url in (title: Copy.chatShowInFinder(), run: { NSWorkspace.shared.activateFileViewerSelecting([url]) }) }
        // asked again as it is pressed: the file may not be what it was when the button was drawn
        let open = ways.open.map { url in (title: Copy.explorerOpenWithSystem(), run: { if fileClick(url, command: true) == .open { NSWorkspace.shared.open(url) } }) }
        let show = (title: Copy.explorerSecretShow(), run: { _ = Task { await model.showSecret() } })
        let (icon, title, line): (AppIcon, String, String) = switch file.state {
        case .secret: (.lock, Copy.explorerSecretTitle(), Copy.explorerSecretLine(name: name))
        case .app: (.package, Copy.explorerAppTitle(), Copy.explorerAppLine())
        case .tooLarge: (.fileText, Copy.explorerTooLargeTitle(), Copy.explorerTooLargeLine(size: Int64(file.size ?? 0).formatted(.byteCount(style: .file))))
        case .empty: (.fileText, Copy.explorerFileEmptyTitle(), Copy.explorerFileEmptyLine(name: name))
        case .missing: (.folderQuestion, Copy.explorerMissingTitle(), Copy.explorerMissingLine())
        case .outside: (.externalLink, Copy.explorerOutsideTitle(), Copy.explorerOutsideLine())
        case .binary, .text, .image: (.fileText, Copy.explorerBinaryTitle(), Copy.explorerBinaryLine())
        }
        let first = file.state == .secret ? show : open ?? finder
        let second = file.state == .secret || open != nil ? finder : nil
        return EmptyStateView(icon: icon, title: title, line: line, action: first, other: second)
    }
}
