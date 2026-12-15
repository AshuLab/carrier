import AppKit

@MainActor func event(_ type: NSEvent.EventType, at point: NSPoint, in view: NSView) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: view.window!.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
}

@MainActor func click(_ view: NSView, at point: NSPoint) {
    NSApp.postEvent(event(.leftMouseUp, at: point, in: view), atStart: false)
    view.mouseDown(with: event(.leftMouseDown, at: point, in: view))
}

/// The point on the text of a character, in the view, for each engine.
@MainActor func point(of index: Int, in column: Column) -> NSPoint {
    if let view = column.asTk2 { return view.point(ofCharacter: index)! }
    let view = column.asToday!, layout = view.layoutManager!
    let glyph = layout.glyphIndexForCharacter(at: index)
    let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: view.textContainer!)
    return NSPoint(x: rect.midX, y: rect.midY)
}

@MainActor func words(_ column: Column) -> String { column.asTk2?.selectedWords ?? column.asToday!.selectedWords }

@MainActor func boxes(of column: Column) -> [(kind: String, rect: NSRect)] {
    Recorder.boxes = []
    Recorder.on = true
    column.message.layoutSubtreeIfNeeded()
    if let rep = column.message.bitmapImageRepForCachingDisplay(in: column.message.bounds) { column.message.cacheDisplay(in: column.message.bounds, to: rep) }
    Recorder.on = false
    return Recorder.boxes
}

@MainActor func pasted(_ column: Column) -> String {
    let board = NSPasteboard(name: NSPasteboard.Name("dev.ashulab.spike-textkit2"))
    board.clearContents()
    // what `copy(_:)` of a text view does, to a pasteboard of its own and not the person's
    _ = column.message.writeSelection(to: board, types: [.string])
    return board.string(forType: .string) ?? "(nothing)"
}

@MainActor func runShot() {
    guard let path = args.dropFirst(2).first else { return }
    let scene = Scene(width: Double(value("--width") ?? "") ?? 560, dark: args.contains("--dark"))
    scene.show()
    let text = scene.tk2.asTk2!.storage.string as NSString
    if args.contains("--select") {
        for column in [scene.today, scene.tk2] { column.message.setSelectedRange(NSRange(location: 20, length: text.length - 60)) }
    }
    if args.contains("--hover") {
        let at = text.range(of: "the docs").location + 2
        for column in [scene.today, scene.tk2] {
            let p = point(of: at, in: column)
            column.message.mouseMoved(with: event(.mouseMoved, at: p, in: column.message))
        }
    }
    scene.settle(0.6)
    print(savePNG(window: scene.window, to: path) ? "saved \(path)" : "could not save \(path)")
}

@MainActor func runChecks() {
    var failures = 0
    func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        print("\(ok ? "ok  " : "FAIL") \(name)\(detail.isEmpty ? "" : ": \(detail)")")
        if ok == false { failures += 1 }
    }
    for width in [560.0, 320.0] {
        print("--- width \(Int(width))")
        let scene = Scene(width: width, dark: false)
        scene.show()
        let (today, tk2) = (scene.today, scene.tk2)
        let text = today.asToday!.string as NSString
        check("same text", today.asToday!.string == tk2.asTk2!.string)

        // the view reports a text layout manager, and the other one is never asked for
        check("a text layout manager", tk2.asTk2!.textLayoutManager != nil)

        // the size
        let (a, b) = (today.fit(today.message, width), tk2.fit(tk2.message, width))
        print("     height today \(a.height), TextKit 2 \(b.height)")
        let natural = (today.cells.flatMap { $0 }.map { today.fit($0, nil).width }, tk2.cells.flatMap { $0 }.map { tk2.fit($0, nil).width })
        print("     natural widths of the table's cells today \(natural.0.map { String(format: "%.1f", $0) }), TextKit 2 \(natural.1.map { String(format: "%.1f", $0) })")

        // the drawing, box by box
        scene.layout()
        scene.settle()
        let (ba, bb) = (boxes(of: today), boxes(of: tk2))
        // a block is one box today and a slice for each line in TextKit 2: its slices joined are compared
        func joined(_ list: [(kind: String, rect: NSRect)]) -> [(kind: String, rect: NSRect)] {
            let blocks = list.filter { $0.kind == "block" }
            let union = blocks.dropFirst().reduce(blocks.first?.rect ?? .zero) { $0.union($1.rect) }
            return list.filter { $0.kind != "block" } + (blocks.isEmpty ? [] : [("block", union)])
        }
        print("     block slices in TextKit 2: \(bb.filter { $0.kind == "block" }.map { $0.rect })")
        let (ja, jb) = (joined(ba), joined(bb))
        for kind in ["chip", "block"] {
            let x = ja.filter { $0.kind == kind }.sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
            let y = jb.filter { $0.kind == kind }.sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
            var worst = (x: 0.0, y: 0.0, w: 0.0, h: 0.0)
            for (p, q) in zip(x, y) {
                worst = (max(worst.x, abs(p.rect.minX - q.rect.minX)), max(worst.y, abs(p.rect.minY - q.rect.minY)), max(worst.w, abs(p.rect.width - q.rect.width)), max(worst.h, abs(p.rect.height - q.rect.height)))
            }
            print("     \(kind) boxes: today \(x.count), TextKit 2 \(y.count); largest difference x \(String(format: "%.1f", worst.x)) y \(String(format: "%.1f", worst.y)) width \(String(format: "%.1f", worst.w)) height \(String(format: "%.1f", worst.h))")
            for (p, q) in zip(x, y) where abs(p.rect.minY - q.rect.minY) > 0.6 || abs(p.rect.minX - q.rect.minX) > 0.6 { print("       today \(p.rect) / TextKit 2 \(q.rect)") }
        }

        // selecting and copying: the words and none of what is only drawn
        let expected = "Fixing the login redirect\nThe redirect loops because useSession returns null on the first render, so the guard sends the person back to /login. See the docs on sessions, edit src/login/index.ts:9 or README.md, and press ⌘K to run it."
        for column in [today, tk2] { column.message.selectAll(nil) }
        let all = (words(today), words(tk2))
        check("select all: same words", all.0 == all.1)
        check("select all: ornaments left out", all.1.hasPrefix(expected), String(all.1.prefix(240)))
        check("select all: nothing of what is drawn (air, arrow, icon)", all.1.contains("\u{00A0}") == false && all.1.contains("\u{2197}") == false && all.1.contains("\u{FFFC}") == false)
        check("select all: pasteboard is the words", pasted(today) == all.0 && pasted(tk2) == all.1)
        let start = text.range(of: "returns null").location, end = text.range(of: "second item").location + 6
        for column in [today, tk2] { column.message.setSelectedRange(NSRange(location: start, length: end - start)) }
        check("selecting across paragraphs: same words", words(today) == words(tk2) && pasted(today) == pasted(tk2), words(tk2).prefix(60).replacingOccurrences(of: "\n", with: "|") + "...")
        let from = text.range(of: "```swift").location, to = text.range(of: "After the block").location + 5
        for column in [today, tk2] { column.message.setSelectedRange(NSRange(location: from, length: to - from)) }
        check("selecting across the block of code: same words", words(today) == words(tk2) && pasted(today) == pasted(tk2), words(tk2).prefix(70).replacingOccurrences(of: "\n", with: "|") + "...")

        // a click on a link and on a file mention
        var clicked: [String: [String]] = ["today": [], "tk2": []]
        today.asToday!.onLink = { link, _ in clicked["today"]!.append((link as? URL)?.absoluteString ?? "\(link)") }
        tk2.asTk2!.onLink = { link, _ in clicked["tk2"]!.append((link as? URL)?.absoluteString ?? "\(link)") }
        for column in [today, tk2] {
            column.message.setSelectedRange(NSRange(location: 0, length: 0))
            click(column.message, at: point(of: text.range(of: "the docs").location + 2, in: column))
            click(column.message, at: point(of: text.range(of: "src/login/index.ts").location + 3, in: column))
            click(column.message, at: point(of: text.range(of: "useSession").location + 3, in: column))
        }
        check("a click on a link and on a file mention", clicked["today"]!.count == 2 && clicked["today"] == clicked["tk2"], "today \(clicked["today"]!), TextKit 2 \(clicked["tk2"]!)")

        // the link lit under the pointer
        for column in [today, tk2] {
            let docs = point(of: text.range(of: "the docs").location + 2, in: column)
            column.message.mouseMoved(with: event(.mouseMoved, at: docs, in: column.message))
            column.message.layoutSubtreeIfNeeded()
        }
        scene.settle(0.2)
        let lit = (boxes(of: today).filter { $0.kind == "chip-lit" }.count, boxes(of: tk2).filter { $0.kind == "chip-lit" }.count)
        check("the link under the pointer is lit, on every line of it", lit.0 > 0 && lit.0 == lit.1, "today \(lit.0), TextKit 2 \(lit.1) boxes")
        today.asToday!.light(at: nil)
        tk2.asTk2!.light(at: nil)
        scene.settle(0.2)
        let off = (boxes(of: today).filter { $0.kind == "chip-lit" }.count, boxes(of: tk2).filter { $0.kind == "chip-lit" }.count)
        check("lit no more when the pointer leaves", off == (0, 0), "\(off)")
        check("still a text layout manager after all of it", tk2.asTk2!.textLayoutManager != nil)
    }
    // the controls: what sends a view back to TextKit 1, so that "a text layout manager" above can fail
    let control = Tk2View.make()
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = control
    control.show(NSAttributedString(string: "text"))
    check("control: before asking for the layout manager, a text layout manager", control.textLayoutManager != nil)
    _ = control.layoutManager
    check("control: after asking for it, none (the view went back to TextKit 1)", control.textLayoutManager == nil)
    print(failures == 0 ? "all checks passed" : "\(failures) failed")
}

@MainActor func dumpFragments() {
    let scene = Scene(width: 560, dark: false)
    scene.show()
    let lm = scene.tk2.asTk2!.textLayoutManager!
    lm.enumerateTextLayoutFragments(from: lm.documentRange.location, options: [.ensuresLayout]) { f in
        let p = (f.textElement as? NSTextParagraph)?.attributedString.string.prefix(14) ?? ""
        print("fragment \(f.layoutFragmentFrame) lines \(f.textLineFragments.map { "\($0.typographicBounds) origin \($0.glyphOrigin)" }) \(p)")
        return true
    }
    let l = scene.today.asToday!.layoutManager!
    l.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: l.numberOfGlyphs)) { rect, used, _, range, _ in
        print("tk1 line rect \(rect) used \(used) \(l.textStorage!.string.prefix(range.location + 8).suffix(8))")
    }
}
