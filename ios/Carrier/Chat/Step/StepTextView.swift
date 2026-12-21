import CarrierCore
import CarrierUI
import SwiftUI
import UIKit

/// The whole text of a step (`StepDocument`): its lines in a monospaced font with their numbers, and long lines that scroll sideways, all of them together, while the numbers stay in view. It is UIKit and not a SwiftUI lazy stack because of what it has to hold:
/// 20,000 lines, a line that is a megabyte, a find that jumps from line 12 to line 19,000 and a text that grows under the finger. A row is as tall as the font says, so the layout knows where every line is without measuring one;
/// a cell draws only the columns around what is on screen (a line is never cut: it is drawn from where the person has scrolled to), so a long line costs what the screen costs; and the numbers are a view the cell moves as the content does.
struct StepText: UIViewRepresentable {
    let document: StepDocument
    /// Changes each time the text is a new one (it grew); comparing it is what keeps a key typed in the find bar from comparing 20,000 lines.
    let revision: Int
    let matches: [LineMatch]
    let current: Int
    /// Changes each time the person asks for another match, and the view goes to `current`.
    let moves: Int
    let handle: StepTextHandle

    func makeUIView(context: Context) -> StepTextView {
        let view = StepTextView()
        handle.view = view
        return view
    }

    func updateUIView(_ view: StepTextView, context: Context) {
        view.apply(document: document, revision: revision, matches: matches, current: current, moves: moves)
    }
}

/// How the screen, and fixture mode's script, reach the view that draws the text.
@MainActor final class StepTextHandle {
    fileprivate(set) weak var view: StepTextView?

    func scroll(toLine line: Int) { view?.scroll(toLine: line) }
    func scrollToEnd() { view?.scrollToEnd(animated: true) }
    /// The first line that is on screen.
    var firstLine: Int { view?.firstLine ?? 0 }
    /// Fixture mode: scrolls the text down and up, and then sideways and back, at `speed` points a second, recording the frames.
    func play(speed: CGFloat) async { await view?.play(speed: speed) }
}

/// What a cell reads to draw: the font, how wide a column is, how tall a row is and how wide the numbers are. One value for all the cells, made again when the font or the text changes.
@MainActor private final class StepStyle {
    let font: UIFont
    let charWidth: CGFloat
    let rowHeight: CGFloat
    let isDiff: Bool
    /// A diff at the phone's largest text sizes has one column of numbers (the line's own, the new side's or the old side's for what was removed): two would take half the screen.
    let compact: Bool
    /// The width of one column of numbers.
    let numberWidth: CGFloat
    let gutterWidth: CGFloat
    let documentWidth: CGFloat
    static let side: CGFloat = 10
    /// A line with a wide character (CJK, emoji) has no column to count by: up to this many UTF-16 units it is drawn whole, and its marks and its ends are where the glyphs are. A longer one still goes by columns, and is off by what its wide characters add.
    static let wholeLimit = 20_000

    init(document: StepDocument, compact: Bool) {
        font = UIFont.code(11.5)
        self.compact = compact && document.isDiff
        charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let spacing = MonospaceStyle.shared.settings.lineHeight.extraSpacing(forSize: font.pointSize)
        rowHeight = ceil(font.lineHeight + spacing) + 2
        isDiff = document.isDiff
        numberWidth = CGFloat(max(document.digits, 2)) * charWidth
        // an output has its number; a diff the old and the new one and the sign of the line
        gutterWidth = Self.side * 2 + 6 + (isDiff ? (self.compact ? numberWidth + charWidth * 1.5 : numberWidth * 2 + charWidth * 1.5 + 6) : numberWidth)
        documentWidth = gutterWidth + CGFloat(document.columns) * charWidth + charWidth * 4
    }

    /// Whether the line is drawn whole: it has a character that is not one column wide, and is not past `wholeLimit`.
    func isWhole(_ text: String) -> Bool { text.utf8.count != text.utf16.count && text.utf16.count <= Self.wholeLimit }

    /// How far from the line's start the character at `offset` (UTF-16 units) is drawn: by columns for a line of one-column characters, by the width of what comes before it for one drawn whole.
    func offset(ofUTF16 offset: Int, in text: String) -> CGFloat {
        guard isWhole(text) else { return CGFloat(offset) * charWidth }
        let before = (text as NSString).substring(to: min(max(offset, 0), text.utf16.count))
        return ceil(NSAttributedString(string: before, attributes: [.font: font]).size().width)
    }
}

/// A row is as tall as the font, whatever it holds: where line `i` is is arithmetic, and so the layout of 20,000 lines costs what the lines on screen cost.
private final class StepLayout: UICollectionViewLayout {
    var rowHeight: CGFloat = 16
    var count = 0
    var contentWidth: CGFloat = 0
    static let top: CGFloat = 8
    static let bottom: CGFloat = 24

    func update(count: Int, rowHeight: CGFloat, contentWidth: CGFloat) {
        guard (count, rowHeight, contentWidth) != (self.count, self.rowHeight, self.contentWidth) else { return }
        (self.count, self.rowHeight, self.contentWidth) = (count, rowHeight, contentWidth)
        invalidateLayout()
    }

    private var width: CGFloat {
        guard let collection = collectionView else { return contentWidth }
        // never narrower than the room there is, so a short text still fills the screen with its tints and does not scroll
        return max(contentWidth, collection.bounds.width - collection.adjustedContentInset.left - collection.adjustedContentInset.right)
    }

    override var collectionViewContentSize: CGSize { CGSize(width: width, height: Self.top + CGFloat(count) * rowHeight + Self.bottom) }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard count > 0 else { return [] }
        let first = max(0, Int(floor((rect.minY - Self.top) / rowHeight)))
        let last = min(count - 1, Int(floor((rect.maxY - Self.top) / rowHeight)))
        return first <= last ? (first...last).map(attributes) : []
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { attributes(indexPath.item) }

    private func attributes(_ item: Int) -> UICollectionViewLayoutAttributes {
        let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: item, section: 0))
        attributes.frame = CGRect(x: 0, y: Self.top + CGFloat(item) * rowHeight, width: width, height: rowHeight)
        return attributes
    }

    /// Only a change of size moves anything: a scroll is the collection's own.
    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool { newBounds.size != collectionView?.bounds.size }
}

@MainActor final class StepTextView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private let layout = StepLayout()
    private let collection: UICollectionView
    private var document = StepDocument(lines: [], isDiff: false)
    private var revision = -1
    private var matches: [LineMatch] = []
    private var current = 0
    private var moves = 0
    private var style: StepStyle
    private var placed = false
    /// The end the person was at when text arrived while their scroll was moving: followed when it comes to rest, if they are still there.
    private var leftBehind: CGFloat?
    private var registration: UICollectionView.CellRegistration<StepLineCell, Int>!

    override init(frame: CGRect) {
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        style = StepStyle(document: document, compact: false)
        super.init(frame: frame)
        registration = UICollectionView.CellRegistration<StepLineCell, Int> { [unowned self] cell, _, line in cell.configure(self, line: line) }
        collection.backgroundColor = .clear
        collection.dataSource = self
        collection.delegate = self
        collection.contentInsetAdjustmentBehavior = .never
        collection.isDirectionalLockEnabled = true
        collection.alwaysBounceHorizontal = false
        collection.showsHorizontalScrollIndicator = true
        collection.indicatorStyle = .default
        collection.isPrefetchingEnabled = false
        collection.remembersLastFocusedIndexPath = false
        addSubview(collection)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: StepTextView, _) in view.fontChanged() }
    }

    required init?(coder: NSCoder) { nil }

    // MARK: what is shown

    func apply(document new: StepDocument, revision: Int, matches: [LineMatch], current: Int, moves: Int) {
        if revision != self.revision {
            let grows = self.revision >= 0 && document.lines.isEmpty == false
            let following = isAtEnd, end = leftBehind ?? bottom
            self.revision = revision
            document = new
            style = StepStyle(document: new, compact: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
            reload()
            // a text that grew goes on in the view of a person who is at its end, and does not move the one who is reading above it
            // never while their scroll moves: past the end that is the system's bounce, which setting the offset would cut
            let moving = collection.isTracking || collection.isDecelerating
            leftBehind = grows && following && moving ? end : nil
            if grows, following, moving == false { scrollToEnd(animated: false) }
        }
        if matches != self.matches || current != self.current {
            self.matches = matches
            self.current = current
            for case let cell as StepLineCell in collection.visibleCells { cell.matchesChanged(self) }
        }
        if moves != self.moves {
            self.moves = moves
            if matches.indices.contains(current) { reveal(matches[current]) }
        }
    }

    private func reload() {
        layout.update(count: document.lines.count, rowHeight: style.rowHeight, contentWidth: style.documentWidth)
        collection.reloadData()
    }

    /// The phone's text size changed: the same line stays at the top.
    private func fontChanged() {
        let line = firstLine
        style = StepStyle(document: document, compact: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
        reload()
        collection.layoutIfNeeded()
        scroll(toLine: line, animated: false)
    }

    // MARK: the geometry

    override func layoutSubviews() {
        super.layoutSubviews()
        collection.frame = bounds
        applyInsets()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        applyInsets()
    }

    /// The bars over the text and under it (the title, the find bar, the keyboard) are insets, so the text starts under them and can be scrolled clear of them. The first time the text is put at its top.
    private func applyInsets() {
        let inset = safeAreaInsets
        guard bounds.width > 0, collection.contentInset != inset || placed == false else { return }
        let atTop = placed == false || collection.contentOffset.y <= -collection.contentInset.top + 1
        collection.contentInset = inset
        collection.verticalScrollIndicatorInsets = inset
        collection.horizontalScrollIndicatorInsets = inset
        placed = true
        if atTop { collection.contentOffset = CGPoint(x: -inset.left, y: -inset.top) }
        layout.invalidateLayout()
    }

    /// The first line on screen.
    var firstLine: Int {
        let top = collection.contentOffset.y + collection.contentInset.top - StepLayout.top
        return min(max(0, Int(top / style.rowHeight)), max(document.lines.count - 1, 0))
    }

    /// The person is at the end of the text, or near enough that the next line is what they are waiting for.
    private var isAtEnd: Bool { collection.contentOffset.y >= (leftBehind ?? bottom) - style.rowHeight * 2 }

    private var bottom: CGFloat { collection.contentSize.height - collection.bounds.height + collection.contentInset.bottom }

    func scrollToEnd(animated: Bool) {
        collection.layoutIfNeeded()
        collection.setContentOffset(CGPoint(x: collection.contentOffset.x, y: max(bottom, -collection.contentInset.top)), animated: animated && UIAccessibility.isReduceMotionEnabled == false)
    }

    func scroll(toLine line: Int, animated: Bool = false) {
        collection.layoutIfNeeded()
        let bottom = collection.contentSize.height - collection.bounds.height + collection.contentInset.bottom
        let y = StepLayout.top + CGFloat(min(max(line, 0), max(document.lines.count - 1, 0))) * style.rowHeight - collection.contentInset.top
        collection.setContentOffset(CGPoint(x: collection.contentOffset.x, y: min(y, max(bottom, -collection.contentInset.top))), animated: animated)
    }

    /// Fixture mode: the text taken from its top to its end and back, and then from its left to its right and back, each recorded, as a finger would drag it.
    func play(speed: CGFloat) async {
        collection.layoutIfNeeded()
        let inset = collection.contentInset
        let lowY = -inset.top, highY = collection.contentSize.height - collection.bounds.height + inset.bottom
        let lowX = -inset.left, highX = collection.contentSize.width - collection.bounds.width + inset.right
        let lines = document.lines.count
        for vertical in [true, false] {
            let (low, high) = vertical ? (lowY, highY) : (lowX, highX)
            guard high > low + 1 else { continue }
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                var position = low
                var direction: CGFloat = 1
                var elapsed = 0.0
                StepMeter.record(String(format: "%@ %.0fpt/s lines=%d", vertical ? "scroll" : "sideways", speed, lines), step: { [weak self] seconds in
                    guard let self else { return false }
                    position += direction * speed * seconds
                    // a few seconds of it are what is measured
                    elapsed += seconds
                    if elapsed > 6 { return false }
                    if position >= high { (position, direction) = (high, -1) }
                    if position <= low, direction < 0 { return false }
                    collection.contentOffset = vertical ? CGPoint(x: collection.contentOffset.x, y: position) : CGPoint(x: position, y: collection.contentOffset.y)
                    return true
                }, finished: { done.resume() })
            }
        }
    }

    /// Goes to the match, in both directions: down or up to its line (centered, unless it is on screen already) and sideways to where it is (a few columns in from the numbers, unless it is on screen already).
    private func reveal(_ match: LineMatch) {
        collection.layoutIfNeeded()
        let inset = collection.contentInset, offset = collection.contentOffset, size = collection.bounds.size
        var target = offset
        let rowTop = StepLayout.top + CGFloat(match.line) * style.rowHeight
        let shownTop = offset.y + inset.top, shownBottom = offset.y + size.height - inset.bottom
        if rowTop < shownTop || rowTop + style.rowHeight > shownBottom {
            target.y = rowTop - inset.top - (size.height - inset.top - inset.bottom - style.rowHeight) / 2
        }
        let line = document.lines[match.line]
        let start = style.gutterWidth + style.offset(ofUTF16: match.start, in: line.text)
        let end = style.gutterWidth + style.offset(ofUTF16: match.start + match.length, in: line.text)
        let shownLeft = offset.x + inset.left + style.gutterWidth, shownRight = offset.x + size.width - inset.right
        if start < shownLeft || end > shownRight {
            target.x = start - style.gutterWidth - inset.left - style.charWidth * 4
        }
        let maxX = collection.contentSize.width - size.width + inset.right
        let maxY = collection.contentSize.height - size.height + inset.bottom
        target.x = min(max(target.x, -inset.left), max(maxX, -inset.left))
        target.y = min(max(target.y, -inset.top), max(maxY, -inset.top))
        // near, it is seen going there; far, it would only be a blur
        let near = abs(target.y - offset.y) < size.height * 2
        collection.setContentOffset(target, animated: near && UIAccessibility.isReduceMotionEnabled == false)
    }

    // MARK: what the cells ask

    /// The matches in `line`, and the one the person is on.
    fileprivate func matches(inLine line: Int) -> (all: ArraySlice<LineMatch>, current: LineMatch?) {
        var (low, high) = (0, matches.count)
        while low < high {
            let middle = (low + high) / 2
            if matches[middle].line < line { low = middle + 1 } else { high = middle }
        }
        var end = low
        while end < matches.count, matches[end].line == line { end += 1 }
        return (matches[low..<end], matches.indices.contains(current) && matches[current].line == line ? matches[current] : nil)
    }

    fileprivate var drawStyle: StepStyle { style }
    fileprivate func line(_ index: Int) -> StepLine { document.lines[index] }
    /// How far the content is scrolled sideways, from the left edge of the numbers' place.
    fileprivate var pinned: CGFloat { max(0, collection.contentOffset.x + collection.contentInset.left) }
    fileprivate var shownWidth: CGFloat { collection.bounds.width - collection.contentInset.left - collection.contentInset.right }

    // MARK: collection

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { document.lines.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: indexPath.item)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        StepMeter.scrolled()
        for case let cell as StepLineCell in collection.visibleCells { cell.scrolled(self) }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { catchUp() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if decelerate == false { Task { @MainActor in catchUp() } }
    }

    private func catchUp() {
        guard leftBehind != nil else { return }
        let there = isAtEnd
        leftBehind = nil
        if there { scrollToEnd(animated: false) }
    }

    /// A long press on a line offers to copy it.
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let line = document.lines[indexPath.item]
        guard line.kind != .gap else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [UIAction(title: Copy.phoneStepCopyLine(), image: UIImage(systemName: "doc.on.doc")) { _ in UIPasteboard.general.string = line.text }])
        }
    }
}

/// One line: the numbers, pinned to the left edge of what is on screen, over the text, which is drawn only for the columns around the screen and moves with the content.
private final class StepLineCell: UICollectionViewCell {
    private let gutter = UIView()
    private let gutterTint = UIView()
    private let edge = UIView()
    private let oldNumber = UILabel()
    private let newNumber = UILabel()
    private let sign = UILabel()
    private let text = UILabel()
    /// The line that says where the server cut the text, drawn across the screen where the person looks.
    private let cutNote = UILabel()
    private var index = 0
    /// The columns of the line the text label holds now.
    private var drawn = 0..<0
    private var line = StepLine(text: "", kind: .plain, old: nil, new: nil)
    private var length = 0
    /// The line has a wide character and is short enough to be drawn whole, at the width its glyphs take (`StepStyle.wholeLimit`).
    private var whole = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        gutter.backgroundColor = UIColor(Color.themeWindow)
        gutter.addSubview(gutterTint)
        edge.backgroundColor = .separator
        gutter.addSubview(edge)
        for label in [oldNumber, newNumber] {
            label.textAlignment = .right
            label.textColor = .tertiaryLabel
            gutter.addSubview(label)
        }
        gutter.addSubview(sign)
        text.lineBreakMode = .byClipping
        text.numberOfLines = 1
        cutNote.textAlignment = .center
        cutNote.textColor = .secondaryLabel
        cutNote.backgroundColor = UIColor(Color.themeRaised)
        cutNote.text = Copy.phoneStepCutHere()
        contentView.addSubview(text)
        contentView.addSubview(cutNote)
        contentView.addSubview(gutter)
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { nil }

    func configure(_ host: StepTextView, line: Int) {
        let style = host.drawStyle
        index = line
        self.line = host.line(line)
        length = self.line.text.utf16.count
        whole = style.isWhole(self.line.text)
        drawn = 0..<0
        let kind = self.line.kind
        let tint = Self.tint(kind)
        contentView.backgroundColor = tint
        gutterTint.backgroundColor = tint
        let isGap = kind == .gap
        text.isHidden = isGap
        cutNote.isHidden = isGap == false
        cutNote.font = style.font
        for label in [oldNumber, newNumber] { label.font = style.font }
        sign.font = style.font
        // an output's one number is in the first column; a diff's two are side by side and then the sign
        let side = StepStyle.side
        let height = style.rowHeight
        if style.isDiff {
            oldNumber.frame = style.compact ? .zero : CGRect(x: side, y: 0, width: style.numberWidth, height: height)
            newNumber.frame = CGRect(x: style.compact ? side : side + style.numberWidth + 6, y: 0, width: style.numberWidth, height: height)
            sign.frame = CGRect(x: newNumber.frame.maxX + style.charWidth * 0.5, y: 0, width: style.charWidth, height: height)
            oldNumber.text = style.compact ? nil : self.line.old.map(String.init)
            newNumber.text = (style.compact ? self.line.new ?? self.line.old : self.line.new).map(String.init)
            sign.text = kind == .added ? "+" : kind == .removed ? "−" : nil
            sign.textColor = kind == .added ? UIColor(Color(Tokens.Status.done)) : UIColor(Color(Tokens.Status.failed))
            sign.isHidden = false
        } else {
            oldNumber.frame = .zero
            newNumber.frame = CGRect(x: side, y: 0, width: style.numberWidth, height: height)
            newNumber.text = self.line.new.map(String.init)
            sign.isHidden = true
        }
        text.font = style.font
        gutter.frame = CGRect(x: host.pinned, y: 0, width: style.gutterWidth, height: height)
        gutterTint.frame = gutter.bounds
        edge.frame = CGRect(x: gutter.bounds.width - 0.5, y: 0, width: 0.5, height: height)
        cutNote.frame = CGRect(x: host.pinned + style.gutterWidth, y: 0, width: max(host.shownWidth - style.gutterWidth, 0), height: height)
        if isGap == false { draw(host, force: true) }
    }

    /// The content moved: the numbers stay where they were on screen, and the text is drawn again only when what is on screen is not in what was drawn.
    func scrolled(_ host: StepTextView) {
        let style = host.drawStyle
        gutter.frame.origin.x = host.pinned
        cutNote.frame = CGRect(x: host.pinned + style.gutterWidth, y: 0, width: max(host.shownWidth - style.gutterWidth, 0), height: style.rowHeight)
        if line.kind != .gap { draw(host, force: false) }
    }

    /// The find changed: the text is drawn again with the marks.
    func matchesChanged(_ host: StepTextView) {
        if line.kind != .gap { draw(host, force: true) }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        drawn = 0..<0
    }

    /// The columns of the line that are on screen and a screen more on each side, with the marks of the find in them. A stretch already drawn that holds what is on screen is left as it is.
    private func draw(_ host: StepTextView, force: Bool) {
        let style = host.drawStyle
        let first = Int(floor(host.pinned / style.charWidth))
        let last = Int(ceil((host.pinned + host.shownWidth - style.gutterWidth) / style.charWidth))
        let visible = max(last - first, 1)
        if force == false, drawn.isEmpty == false || length == 0 {
            // what is on screen is well inside the stretch drawn, or the stretch already reaches the end of the line
            let startsOk = drawn.lowerBound == 0 || first >= drawn.lowerBound + visible / 2
            let endsOk = drawn.upperBound == length || last <= drawn.upperBound - visible / 2
            if startsOk, endsOk { return }
        }
        let margin = max(visible, 60)
        let lower = whole ? 0 : max(0, min(first - margin, length))
        let upper = whole ? length : min(length, max(last + margin, lower))
        drawn = lower..<upper
        let shown = line.text as NSString
        let piece = NSMutableAttributedString(string: shown.substring(with: NSRange(location: lower, length: upper - lower)), attributes: [.font: style.font, .foregroundColor: Self.ink(line.kind)])
        let found = host.matches(inLine: index)
        for match in found.all {
            let start = max(match.start, lower), end = min(match.start + match.length, upper)
            guard start < end else { continue }
            piece.addAttribute(.backgroundColor, value: match == found.current ? Self.currentMark : Self.mark, range: NSRange(location: start - lower, length: end - start))
        }
        text.attributedText = piece
        if whole {
            // the glyphs' own width, and a little more
            text.frame = CGRect(x: style.gutterWidth, y: 0, width: ceil(piece.size().width + style.charWidth * 2), height: style.rowHeight)
        } else {
            // a little more than the columns say, for a character that is wider than a column
            text.frame = CGRect(x: style.gutterWidth + CGFloat(lower) * style.charWidth, y: 0, width: ceil(CGFloat(upper - lower + 4) * style.charWidth), height: style.rowHeight)
        }
    }

    private static let mark = UIColor.systemYellow.withAlphaComponent(0.45)
    private static let currentMark = UIColor.systemOrange.withAlphaComponent(0.9)

    private static func tint(_ kind: StepLineKind) -> UIColor {
        switch kind {
        case .added: UIColor(Color(Tokens.Status.done)).withAlphaComponent(0.14)
        case .removed: UIColor(Color(Tokens.Status.failed)).withAlphaComponent(0.14)
        case .hunk: UIColor.label.withAlphaComponent(0.05)
        case .plain, .meta, .gap: .clear
        }
    }

    private static func ink(_ kind: StepLineKind) -> UIColor {
        switch kind {
        case .hunk: .systemBlue
        case .meta: .secondaryLabel
        case .plain, .added, .removed, .gap: .label
        }
    }

    // MARK: VoiceOver

    /// "Line 12, text": a change says whether it was added or deleted first, as the Mac's diff does.
    override var accessibilityLabel: String? {
        get {
            if line.kind == .gap { return Copy.phoneStepCutHere() }
            // a very long line is read up to where it is worth listening
            let words = line.text.count > 2_000 ? String(line.text.prefix(2_000)) + "…" : line.text
            let number = line.new ?? line.old
            let spoken: String
            if let number {
                spoken = words.isEmpty ? Copy.phoneStepLineEmpty(number: String(number)) : Copy.phoneStepLineSpoken(number: String(number), text: words)
            } else {
                spoken = words
            }
            switch line.kind {
            case .added: return "\(Copy.explorerRowAdded()) \(spoken)"
            case .removed: return "\(Copy.explorerRowDeleted()) \(spoken)"
            case .plain, .hunk, .meta, .gap: return spoken
            }
        }
        set {}
    }
}
