import CarrierCore
import SwiftUI

/// A fenced block of an agent's message: the language by name (or the file it is from) over the code, coloured by what each piece is. A diff
/// tints its added and removed lines, a shell session greys its prompts, and Copy, which shows when the pointer is over the block on the Mac and always on the iPhone, takes
/// what can be pasted. Numbers show from five lines, a block of more than 25 folds under Show more lines, and long lines scroll sideways
/// or wrap, as the monospace settings say. The language, the pieces of the code, the lines of a diff, the words Copy takes and the settings are
/// values the area gives (`CodeBlockView(language:file:code:)`); the piece draws them. A block with a `diagram` shows its image in
/// place of the code, with a choice between the two and a button to see it large, or says in the header why it could not be drawn.
public struct CodeBlockView: View {
    /// What a piece of code is, which gives it its color.
    public enum Role: Equatable { case plain, prompt, keyword, string, number, comment, function, type }

    /// A piece of code and what it is.
    public struct Run: Equatable {
        var text: String
        var role: Role

        public init(text: String, role: Role) {
            self.text = text
            self.role = role
        }
    }

    /// One line of a diff, which gives it its tint.
    public enum DiffLine: Equatable { case added, removed, hunk, meta, context }

    /// What a diagram block shows beside its code: a drawn image (with an action to open it large) or why there is none.
    public enum Diagram {
        case image(PlatformImage, expand: () -> Void)
        case failed(String)
    }

    /// What the header calls the language ("JavaScript", the fence's own word, "Code").
    let name: String
    var file: String?
    let code: String
    /// What Copy puts on the pasteboard: the code as it can be pasted (a shell session without its prompts).
    let copyText: String
    /// The block is a diff: its lines are tinted by `diffLines` and not coloured by `runs`.
    let isDiff: Bool
    /// The pieces of the text of the code that shows (all of it, or what is left unfolded).
    let runs: (String) -> [Run]
    /// The kind of each line of `code`, for a diff.
    var diffLines: [DiffLine] = []
    let monospace: MonospaceSettings
    /// From which line the block folds, and how many lines a fold must hide to be worth its button (a message's block spares itself a
    /// fold of a few lines; a tool's output folds where the person's Output length setting says).
    var foldAfter = 25
    var spare = 4
    /// Only this many lines are drawn, with a quiet note of how many more there are and no way to open them here (the first lines of a step's output in the phone's feed; Copy still takes it all).
    var preview: Int?
    /// How many more lines there are than `code` holds, which is only their first lines (a step's output in the phone's feed: joining and splitting all of it for each draw is what a long output cannot afford).
    var more = 0
    /// What Copy puts on the pasteboard when it is not `copyText`: the whole text, made when the person taps and not before.
    var copyAll: (() -> String)?
    /// What the note of the lines left out does, when there is a way to them: it is then a button, "See all".
    var seeAll: (() -> Void)?
    /// What the code draws, or why it could not; nil for plain code.
    var diagram: Diagram?

    public init(
        name: String,
        file: String? = nil,
        code: String,
        copyText: String,
        isDiff: Bool,
        runs: @escaping (String) -> [Run],
        diffLines: [DiffLine] = [],
        monospace: MonospaceSettings,
        foldAfter: Int = 25,
        spare: Int = 4,
        preview: Int? = nil,
        more: Int = 0,
        copyAll: (() -> String)? = nil,
        seeAll: (() -> Void)? = nil,
        diagram: Diagram? = nil
    ) {
        self.name = name
        self.file = file
        self.code = code
        self.copyText = copyText
        self.isDiff = isDiff
        self.runs = runs
        self.diffLines = diffLines
        self.monospace = monospace
        self.foldAfter = foldAfter
        self.spare = spare
        self.preview = preview
        self.more = more
        self.copyAll = copyAll
        self.seeAll = seeAll
        self.diagram = diagram
    }

    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false
    @State private var expanded = false
    @State private var showsCode = false
    @State private var width: CGFloat = 0

    /// A taller drawing shrinks to this; the large view is where it is read.
    public static let drawingHeight: CGFloat = 360
    /// The air over the first line and under the last one, plain code and diff alike.
    private static let codePadding: CGFloat = Tokens.Space.s14

    /// Long lines wrap or scroll sideways as the monospace settings say.
    private var wrapped: Bool { monospace.wrapLongLines }
    private var lines: [String] { code.components(separatedBy: "\n") }
    /// A fold hiding two lines is not worth a button.
    private var foldable: Bool { preview == nil && lines.count > foldAfter + spare }
    private var folds: Bool { foldable && expanded == false }
    private var shownLines: [String] { preview.map { Array(lines.prefix($0)) } ?? (folds ? Array(lines.prefix(foldAfter)) : lines) }
    /// How many lines the preview leaves out.
    private var cutLines: Int { (preview.map { max(0, lines.count - $0) } ?? 0) + more }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            header
            if case let .image(image, expand) = diagram, showsCode == false {
                picture(image, expand: expand)
            } else {
                // a horizontal scroll offers its content no width to wrap at, so a block that wraps has none: the text takes the width of the card
                if wrapped { content } else { ScrollView(.horizontal) { content } }
                if foldable { foldButton }
                if cutLines > 0 { moreNote }
            }
        }
        // the header and the fold are tints inside the shape; glass draws the edge, so there is no border to meet the corners badly
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .glassSurface(.regular.tint(scheme == .dark ? Color.black.opacity(0.3) : nil), flat: scheme == .dark ? Color.black.opacity(0.28) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { hovering = inside } }
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let file {
                Text(file).scaledFont(11.5, weight: .medium).lineLimit(1).truncationMode(.head)
                Text(name).scaledFont(11).foregroundStyle(.tertiary).lineLimit(1)
            } else {
                Text(name).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1)
            }
            if case let .failed(problem) = diagram {
                Text(problem).scaledFont(11).foregroundStyle(.orange).lineLimit(1)
            }
            Spacer(minLength: 0)
            if case let .image(_, expand) = diagram {
                #if os(iOS) // iOS only: a finger needs 44 pt, and the choice takes the drag that scrolls the feed
                fingerButton(showsCode ? .eye : .code, name: showsCode ? Copy.pieceDrawingShow() : Copy.pieceDrawingCode()) { showsCode.toggle() }
                fingerButton(.arrowsMaximize, name: Copy.pieceDrawingExpand(), action: expand)
                #else
                SegmentedChoice(options: [(false, Copy.pieceDrawingShow(), nil), (true, Copy.pieceDrawingCode(), nil)], selection: $showsCode, fills: true)
                    .fixedSize()
                IconButton(icon: .arrowsMaximize, name: Copy.pieceDrawingExpand(), action: expand)
                #endif
            }
            CodeCopyButton(text: { copyAll?() ?? copyText }, visible: hovering)
        }
        .padding(.leading, Tokens.Space.s14).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s6)
        .background(Color.primary.opacity(0.045))
    }

    #if os(iOS)
    private func fingerButton(_ icon: AppIcon, name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Glyph(icon, size: 14).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.carrier(.bare))
            .accessibilityLabel(name)
    }
    #endif

    /// The drawing at its own size, or smaller to fit; a click shows it large.
    private func picture(_ image: PlatformImage, expand: @escaping () -> Void) -> some View {
        Image(platform: image).resizable().aspectRatio(contentMode: .fit)
            .frame(maxWidth: image.size.width, maxHeight: min(image.size.height, Self.drawingHeight))
            .frame(maxWidth: .infinity).padding(Tokens.Space.s14)
            .contentShape(Rectangle())
            .onTapGesture(perform: expand)
            .accessibilityLabel(image.accessibleName ?? name)
    }

    @ViewBuilder private var content: some View {
        if isDiff { diff } else { highlighted }
    }

    @ViewBuilder private var highlighted: some View {
        if wrapped, monospace.lineNumbers {
            wrappedNumbered
        } else {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                if monospace.lineNumbers {
                    Text((1...shownLines.count).map(String.init).joined(separator: "\n"))
                        .foregroundStyle(.tertiary).multilineTextAlignment(.trailing).textSelection(.disabled).accessibilityHidden(true)
                }
                Text(attributed(runs(shownLines.joined(separator: "\n"))))
            }
            .codeFont(11.5)
            .textSelection(.enabled)
            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Self.codePadding)
            .fixedSize(horizontal: wrapped == false, vertical: true)
            .frame(maxWidth: wrapped ? .infinity : nil, alignment: .leading)
        }
    }

    /// Wrapped lines under numbers: one text over a row a line, so a drag selects across lines as in any text and a number stays beside the
    /// first row of its line however many rows the line takes. The rows are there only for their size (their text is hidden, and wraps as the
    /// text over them does) and carry the numbers.
    private var wrappedNumbered: some View {
        layered(attributed(runs(shownLines.joined(separator: "\n"))), rows: shownLines, numbered: true)
    }

    /// The text of a block over a row per line: `numbered` draws the line numbers in the rows, `tint` and `bar` a row's background and the
    /// bar at its left edge, by row (a diff's added and removed lines).
    private func layered(
        _ text: AttributedString, rows: [String], numbered: Bool, tint: [Color] = [], bar: [Color?] = []
    ) -> some View {
        VStack(alignment: .leading, spacing: rowSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(alignment: .top, spacing: Tokens.Space.s12) {
                    if numbered {
                        ZStack(alignment: .trailing) {
                            Text("\(rows.count)").hidden()
                            Text("\(index + 1)").foregroundStyle(.tertiary)
                        }
                        .textSelection(.disabled).accessibilityHidden(true)
                    }
                    Text(row.isEmpty ? " " : row).hidden().accessibilityHidden(true).textSelection(.disabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, Tokens.Space.s14)
                .frame(minWidth: wrapped ? 0 : width, maxWidth: .infinity, alignment: .leading)
                .background(index < tint.count ? tint[index] : .clear)
                .overlay(alignment: .leading) { if index < bar.count, let color = bar[index] { Rectangle().fill(color).frame(width: 2) } }
            }
        }
        .overlay(alignment: .topLeading) {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                if numbered { Text("\(rows.count)").hidden().accessibilityHidden(true) }
                Text(text).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Tokens.Space.s14)
        }
        .codeFont(11.5)
        .textSelection(.enabled)
        .padding(.vertical, Self.codePadding)
        .fixedSize(horizontal: wrapped == false, vertical: true)
    }

    /// The air between the lines that a text puts itself and rows do not: a block keeps one line height wrapped or not.
    private var rowSpacing: CGFloat {
        monospace.lineHeight.extraSpacing(forSize: monospace.font(11.5).pointSize)
    }

    private var diff: some View {
        let kinds = diffLines
        var text = AttributedString()
        for (index, line) in shownLines.enumerated() {
            var piece = AttributedString(line + (index == shownLines.count - 1 ? "" : "\n"))
            switch kinds[index] {
            case .hunk: piece.foregroundColor = Color.blue.opacity(0.85)
            case .meta: piece.foregroundColor = .secondary
            default: break
            }
            text.append(piece)
        }
        return layered(text, rows: shownLines, numbered: false, tint: kinds.map(tint), bar: kinds.map(bar))
    }

    /// How many lines the block leaves out: a button that opens them all (a finger-tall row, as the fold's) when there is a way to them, and a quiet note when there is none.
    @ViewBuilder private var moreNote: some View {
        #if os(iOS)
        if let seeAll {
            Button(action: seeAll) {
                HStack(spacing: Tokens.Space.s6) {
                    // one line that shrinks at the largest text sizes: a second line made the card (which opens by a measured height) cut the button
                    Text(Copy.phoneStepSeeAll(count: cutLines)).scaledFont(13, weight: .medium).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    Glyph(.chevronRight, size: 12)
                }
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, Tokens.Space.s14).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(Color.primary.opacity(0.04))
            .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5) }
        } else {
            note
        }
        #else
        note
        #endif
    }

    private var note: some View {
        Text(Copy.phoneStepMoreLines(count: cutLines))
            .foldFont(11.5).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Space.s14).padding(.bottom, Tokens.Space.s10)
    }

    private var foldButton: some View {
        Button { withAnimation(.smooth(duration: 0.2)) { expanded.toggle() } } label: {
            Text(expanded ? Copy.pieceFoldShowLess() : Copy.pieceFoldShowMore(count: lines.count - foldAfter))
                .scaledFont(11.5).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, Tokens.Space.s8).fingerTall().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Color.primary.opacity(0.04))
        .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5) }
    }

    private func tint(_ kind: DiffLine) -> Color {
        switch kind {
        case .added: Color.green.opacity(0.14)
        case .removed: Color.red.opacity(0.14)
        default: .clear
        }
    }

    private func bar(_ kind: DiffLine) -> Color? {
        switch kind {
        case .added: .green
        case .removed: .red
        default: nil
        }
    }

    private func attributed(_ runs: [Run]) -> AttributedString {
        var out = AttributedString()
        for run in runs {
            var piece = AttributedString(run.text)
            if let color = CodeColors.color(run.role) { piece.foregroundColor = color }
            out.append(piece)
        }
        return out
    }
}

extension CodeBlockView.Role {
    public init(_ kind: CodeTokenKind) {
        switch kind {
        case .plain: self = .plain
        case .prompt: self = .prompt
        case .keyword: self = .keyword
        case .string: self = .string
        case .number: self = .number
        case .comment: self = .comment
        case .function: self = .function
        case .type: self = .type
        }
    }

    /// Its colour wherever code is drawn; nil for the text's own.
    var color: Color? { CodeColors.color(self) }
}

/// The colours of the pieces of code: a palette for each look, readable on the block's tint.
private enum CodeColors {
    static func color(_ role: CodeBlockView.Role) -> Color? {
        switch role {
        case .plain: nil
        case .prompt: .secondary.opacity(0.7)
        case .keyword: Color(Tokens.Syntax.keyword)
        case .string: Color(Tokens.Syntax.string)
        case .number: Color(Tokens.Syntax.number)
        case .comment: Color(Tokens.Syntax.comment)
        case .function: Color(Tokens.Syntax.function)
        case .type: Color(Tokens.Syntax.type)
        }
    }
}

/// The block's copy button: an icon that shows with the pointer over the block (always on the iPhone, where there is no pointer and the target is 44 pt),
/// and a green check for a moment once it copied.
private struct CodeCopyButton: View {
    /// Made when the person taps: a step's whole output is not joined for each draw of its first lines.
    let text: () -> String
    let visible: Bool
    @State private var copied = false

    var body: some View {
        let copy = {
            copyToPasteboard(text())
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        }
        #if os(iOS) // iOS only: no hover to show it, and a finger needs 44 pt
        Button(action: copy) { Glyph(copied ? .check : .copy, size: 14).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.carrier(.bare))
            .foregroundStyle(copied ? Color.green : Color.primary)
            .accessibilityLabel(Copy.pieceCopyCode())
        #else
        IconButton(icon: copied ? .check : .copy, name: Copy.pieceCopyCode(), action: copy)
            .foregroundStyle(copied ? Color.green : Color.primary)
            .opacity(visible || copied ? 1 : 0)
        #endif
    }
}
