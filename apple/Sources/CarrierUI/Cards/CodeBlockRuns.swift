import CarrierCore
import SwiftUI

extension CodeBlockView.DiffLine {
    init(_ kind: DiffLineKind) {
        switch kind {
        case .added: self = .added
        case .removed: self = .removed
        case .hunk: self = .hunk
        case .meta: self = .meta
        case .context: self = .context
        }
    }
}

extension CodeBlockView {
    /// A fenced block of `code` in `language` (named, or guessed from the code when it is nil): the chat's highlighting, the diff's lines and the words Copy takes
    /// are `CarrierCore`'s, and the monospace settings are the app's now.
    public init(language: String?, file: String? = nil, code: String, foldAfter: Int = 25, spare: Int = 4, preview: Int? = nil, more: Int = 0, copyAll: (() -> String)? = nil, seeAll: (() -> Void)? = nil, diagram: Diagram? = nil, keepsCode: Binding<Bool>? = nil) {
        let resolved = resolvedCodeLanguage(language, code: code)
        var monospace = MonospaceStyle.shared.settings
        // a drawing made of characters keeps its lines whole and scrolls, whatever the setting says
        if isTextDrawing(language: language, code: code) { monospace.wrapLongLines = false }
        // the first lines of an output are read by number; a diff has its own marks
        if preview != nil, resolved != "diff" { monospace.lineNumbers = true }
        self.init(
            name: codeLanguageName(language, resolved: resolved), file: file, code: code, copyText: codeCopyText(code, language: resolved), isDiff: resolved == "diff",
            runs: { text in codeTokens(text, language: resolved).map { Run(text: $0.text, role: Role($0.kind)) } },
            diffLines: resolved == "diff" ? CarrierCore.diffLines(code).map(DiffLine.init) : [], monospace: monospace, foldAfter: foldAfter, spare: spare, preview: preview,
            more: more, copyAll: copyAll, seeAll: seeAll, diagram: diagram, keepsCode: keepsCode
        )
    }
}
