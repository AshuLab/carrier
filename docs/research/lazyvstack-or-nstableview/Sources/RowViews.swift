import AppKit
import SwiftUI

/// The column of the conversation: 720 points wide and centred, 40 of air at each side, as in the app.
struct Column<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(.horizontal, 40).frame(maxWidth: 800).frame(maxWidth: .infinity)
    }
}

/// SPIKE_PLAIN=1 draws the message with a SwiftUI `Text` instead of the text view, to tell which of the two a result belongs to.
let plainText = ProcessInfo.processInfo.environment["SPIKE_PLAIN"] != nil

struct RowView: View {
    let row: Row
    var body: some View {
        Group {
            switch row.kind {
            case .user:
                HStack { Spacer(minLength: 60); Text(row.text).font(.system(size: 13)).padding(10).background(RoundedRectangle(cornerRadius: 10).fill(.quaternary)) }
            case .tools:
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                        HStack(spacing: 6) { Image(systemName: "terminal").font(.system(size: 11)); Text(line).font(.system(size: 11, design: .monospaced)).lineLimit(1) }
                    }
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            case .agent:
                if let stream = row.stream { StreamingBlock(state: stream, id: row.id) } else if let text = row.attributed { if plainText { Text(text.string).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading) } else { TextBlock(text: text, id: row.id) } }
            case .code:
                VStack(alignment: .leading, spacing: 0) { ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in Text(line).font(.system(size: 12, design: .monospaced)) } }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
            case .notice:
                Text(row.text).font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 14)
    }
}

struct StreamingBlock: View {
    let state: StreamState
    let id: Int
    var body: some View { TextBlock(text: state.text, id: id, cached: false) }
}

/// The text of a message: an `NSTextView` over TextKit 2 (the app's `MarkdownText`), measured by one shared layout without making a view.
struct TextBlock: NSViewRepresentable {
    let text: NSAttributedString
    let id: Int
    var cached = true

    func makeNSView(context: Context) -> NSTextView {
        let view = NSTextView(usingTextLayoutManager: true)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textStorage?.setAttributedString(text)
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        if view.textStorage?.length != text.length || cached == false { view.textStorage?.setAttributedString(text) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 600
        return MainActor.assumeIsolated { CGSize(width: width, height: TextHeights.shared.height(of: text, id: cached ? id : nil, width: width)) }
    }
}

/// One layout that is given each message in turn (docs/research/textkit-2-one-message.md): the height of a message, kept by row and width.
@MainActor final class TextHeights {
    static let shared = TextHeights()
    private let storage = NSTextContentStorage()
    private let layout = NSTextLayoutManager()
    private let container = NSTextContainer()
    private var kept: [Int: [Int: CGFloat]] = [:]
    var layouts = 0

    private init() {
        container.lineFragmentPadding = 0
        layout.textContainer = container
        storage.addTextLayoutManager(layout)
    }

    func height(of text: NSAttributedString, id: Int?, width: CGFloat) -> CGFloat {
        let w = Int(width.rounded())
        if let id, let known = kept[id]?[w] { return known }
        layouts += 1
        container.size = CGSize(width: width, height: 0)
        storage.attributedString = text
        layout.ensureLayout(for: layout.documentRange)
        let height = ceil(layout.usageBoundsForTextContainer.height)
        if let id { kept[id, default: [:]][w] = height }
        return height
    }
}

/// A row's height at a width, read from a hosting controller that is only measured: what an `NSTableView` of hosted SwiftUI rows needs for each row it knows a height of.
@MainActor final class Measurer {
    private let controller = NSHostingController(rootView: Column { RowView(row: Row(id: -1, kind: .notice, lines: [""], attributed: nil)) })
    func height(of row: Row, width: CGFloat) -> CGFloat {
        controller.rootView = Column { RowView(row: row) }
        return ceil(controller.sizeThatFits(in: NSSize(width: width, height: 100_000)).height)
    }
}
