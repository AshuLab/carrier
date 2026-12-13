import Foundation

// What the preview of the file explorer does around the open file: back and forward through what was opened, find in its text and copy it
// (docs/specs/file-explorer.md, "Around the preview"). The buttons are the panel's: ⌘[ and ⌘] stay the window's.

extension FileExplorerModel {
    public var canGoBack: Bool { history.canGoBack }
    public var canGoForward: Bool { history.canGoForward }

    /// Where the person is now, as the history keeps it. Called each time the preview is given something to show.
    func recordVisit() {
        guard let openFile else { return }
        history.visit(FilePlace(path: openFile, folder: previewsFolder, line: focus?.line))
    }

    /// The item the app was left with is the first place of this run.
    func seedHistory(file: String?, folder: Bool, line: Int?) {
        if let file { history.visit(FilePlace(path: file, folder: folder, line: line)) }
    }

    public func goBack() async {
        if let place = history.back() { await go(to: place) }
    }

    public func goForward() async {
        if let place = history.forward() { await go(to: place) }
    }

    /// A place of the history shown again. One that is gone says so, as when it is opened from anywhere else; the history is not touched.
    private func go(to place: FilePlace) async {
        guard place.folder == false else { return await goToFolder(place.path) }
        await expandAncestors(of: place.path)
        selected = place.path
        // the line of the one on view is not this place's: it is what the history says, and nothing else
        focus = nil
        await open(place.path)
        if let line = place.line { focus = LineFocus(line: line, count: (focus?.count ?? 0) + 1) }
    }

    /// The text of the open file, which is what the person sees and has asked for: a probable secret has it only once they asked, and a file cut at 1 MiB gives that much.
    public var copyableText: String? {
        guard shownTab == .file, folderPreview == nil, file?.state == .text else { return nil }
        return file?.text
    }

    /// Opens the find bar over the text of the open file; a Markdown file is shown as its source, which is what is searched. False when there is no text to search.
    @discardableResult public func openFind() -> Bool {
        guard copyableText != nil, let openFile else { return false }
        if isMarkdownFile(openFile) { showsSource = true }
        find.open()
        return true
    }
}
