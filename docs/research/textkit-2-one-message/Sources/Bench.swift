import AppKit

// The two ways of building the text of 5,000 messages, and today's, one in each run of the program so that the memory of one does not count for another:
//   bench today|views|shared [messages]      open: the heights of all the messages known (the views of today and of `views` are kept)
//   bench stream today|views|tail <chars>    a streamed update: the message grows at its end by a few characters each time
// `today` is TextKit 1 as the app is, a view per message and a second layout for its height; `views` is a view per message over TextKit 2 that is measured by its own
// layout; `shared` is one layout over TextKit 2 that is given each message in turn to read its height, with a view only for the rows on screen.

let benchWidth: CGFloat = 640

func footprint() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Int(info.phys_footprint)
}

func milliseconds(_ block: () -> Void) -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    block()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
}

func percentile(_ values: [Double], _ p: Double) -> Double {
    let sorted = values.sorted()
    return sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))]
}

/// Messages of every length an agent writes: a line, a paragraph, a list, a long report with code.
@MainActor func corpus(_ count: Int) -> [NSAttributedString] {
    let look = Look()
    return (0..<count).map { i in
        switch i % 6 {
        case 0:
            return look.message([look.line([.text("Done \(i). Ran "), .code("pnpm test"), .text(" and it passes.")])])
        case 1:
            return look.message([look.heading("Result \(i)"), look.line([.text("The guard in "), .file("src/login/index.ts:\(i % 90)", named: true), .text(" waits for "), .code("status"), .text(" before it decides. See "), .link("the docs", "https://example.com/\(i)"), .text(" for why the first render has no session, which is what made the redirect loop, and what the fix does about it for every route.")])])
        case 2: return look.message(Array(sampleMessageParts(look, i)))
        case 3:
            return look.message((0..<3).map { k in look.line([.text("Paragraph \(k) of \(i). The change touches "), .code("useSession"), .text(" and "), .file("src/auth/guard.ts", named: false), .text(", so the redirect waits. "), .text(String(repeating: "More words to make the line wrap onto the next one. ", count: 2 + (i + k) % 3)), .key("⌘K")])})
        case 4:
            return look.message((0..<6).map { k in look.item(k % 3 == 2 ? "◦" : "•", [.text("Item \(k) of \(i) with "), .code("code"), .text(" and a "), .link("link", "https://example.com/\(k)"), .text(" that goes on a little, long enough to wrap in a narrow view when it has to.")], level: k % 3 == 2 ? 1 : 0)})
        default:
            return look.message((0..<5).map { k in look.line([.text(String(repeating: "A long paragraph of the report number \(i) that says what was found, with the files it looked at and the commands it ran. ", count: 3 + k % 2)), .code("pnpm typecheck"), .text(".")])} + [look.codeBlock(language: "ts", code: "const a = 1\nconst b = 2\nreturn a + b", first: false)])
        }
    }
}

@MainActor func sampleMessageParts(_ look: Look, _ i: Int) -> [NSAttributedString] {
    [look.heading("Fixing \(i)"), look.line([.text("The redirect loops because "), .code("useSession"), .text(" is null on the first render. See "), .link("the docs", "https://example.com/d"), .text(" and edit "), .file("src/login/index.ts:9", named: true), .text(".")]),
     look.item("•", [.text("Wait for the "), .code("status"), .text(" to be authenticated.")], level: 0),
     look.codeBlock(language: "swift", code: "func redirect() -> String {\n    return \"/\"\n}", first: false),
     look.line([.text("After the block, a closing line with "), .code("code"), .text(".")])]
}

@MainActor func runBench(_ count: Int) {
    let words = Array(args.dropFirst(2))
    if words.first == "stream" { return runStream(words.dropFirst().first ?? "tail", Int(words.dropFirst(2).first ?? "") ?? 2000) }
    let kind = words.first ?? "today"
    let n = Int(words.dropFirst().first ?? "") ?? 5000
    let texts = corpus(n)
    let characters = texts.reduce(0) { $0 + $1.length }
    let before = footprint()
    var heights: [CGFloat] = []
    var kept: [Any] = []
    var open = 0.0
    switch kind {
    case "today":
        open = milliseconds {
            for text in texts {
                autoreleasepool {
                    let view = TodayView.make()
                    view.show(text)
                    heights.append(view.fitting(width: benchWidth).height)
                    kept.append(view)
                }
            }
        }
    case "views":
        open = milliseconds {
            for text in texts {
                autoreleasepool {
                    let view = Tk2View.make()
                    view.show(text)
                    heights.append(view.fitting(width: benchWidth).height)
                    kept.append(view)
                }
            }
        }
    default:
        let layout = SharedLayout(width: benchWidth)
        open = milliseconds { for text in texts { autoreleasepool { heights.append(layout.height(of: text)) } } }
        kept.append(layout)
    }
    let after = footprint()
    if let path = ProcessInfo.processInfo.environment["HEIGHTS"] { try? heights.map { String(describing: $0) }.joined(separator: "\n").write(toFile: path + "." + kind, atomically: true, encoding: .utf8) }
    print("\(kind): \(n) messages (\(characters / 1000) k characters, mean height \(Int(heights.reduce(0, +) / CGFloat(n))) pt): open \(String(format: "%.0f", open)) ms, memory \(String(format: "%.0f", Double(after - before) / 1_048_576)) MB, \(String(format: "%.1f", Double(after - before) / Double(n) / 1024)) KB a message")
    if kind == "shared" {
        // the rows on screen: a view of TextKit 2 made when a row comes in, which lays its own text out for drawing
        var visible: [Tk2View] = []
        let rows = 40
        let made = milliseconds { for text in texts.prefix(rows) { let view = Tk2View.make(); view.show(text); view.frame = NSRect(x: 0, y: 0, width: benchWidth, height: 10); _ = view.fitting(width: benchWidth); visible.append(view) } }
        print("shared: a view for a row that comes in: \(String(format: "%.2f", made / Double(rows))) ms")
        kept.append(visible)
    }
    _ = kept.count
}

/// One layout over TextKit 2, given each message in turn: its height is read and the layout forgets the message when the next one comes.
@MainActor final class SharedLayout {
    let content = NSTextContentStorage()
    let layout = NSTextLayoutManager()
    let container: NSTextContainer

    init(width: CGFloat) {
        container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        content.addTextLayoutManager(layout)
        layout.textContainer = container
    }

    func height(of text: NSAttributedString) -> CGFloat {
        content.textStorage?.setAttributedString(text)
        layout.ensureLayout(for: layout.documentRange)
        return ceil(layout.usageBoundsForTextContainer.height) + layout.hangOfLastLine
    }
}

@MainActor func runStream(_ kind: String, _ characters: Int) {
    let look = Look()
    // a message of about `characters` characters, as paragraphs; each update adds a few words to the last one, which is what a streamed answer does
    var paragraphs: [NSAttributedString] = []
    var size = 0
    var k = 0
    while size < characters {
        let p = look.line([.text("Paragraph \(k). The change touches "), .code("useSession"), .text(" and "), .link("the docs", "https://example.com"), .text(", so the redirect waits for the status before it decides what to do next. ")])
        paragraphs.append(p)
        size += p.length
        k += 1
    }
    func message(_ extra: Int) -> NSAttributedString {
        var parts = paragraphs
        parts.append(look.line([.text("The end that grows: " + String(repeating: "word ", count: extra))]))
        return look.message(parts)
    }
    let tk1 = TodayView.make(), tk2 = Tk2View.make()
    var times: [Double] = []
    func tailEdit(_ old: NSAttributedString, _ new: NSAttributedString) -> (NSRange, NSAttributedString) {
        // what is the same at the start stays; the end is replaced
        let a = old.string as NSString, b = new.string as NSString
        var common = 0
        let limit = min(a.length, b.length)
        while common < limit, a.character(at: common) == b.character(at: common) { common += 1 }
        // back to the start of the paragraph, so a box that was cut by the edit is made again whole
        common = a.paragraphRange(for: NSRange(location: min(common, max(a.length - 1, 0)), length: 0)).location
        return (NSRange(location: common, length: a.length - common), new.attributedSubstring(from: NSRange(location: common, length: b.length - common)))
    }
    var current = message(0)
    switch kind {
    case "today": tk1.show(current); _ = tk1.fitting(width: benchWidth)
    case "today-tail": tk1.show(current); tk1.frame.size.width = benchWidth; tk1.layoutManager!.ensureLayout(for: tk1.textContainer!)
    default: tk2.show(current); _ = tk2.fitting(width: benchWidth)
    }
    for update in 1...200 {
        let next = message(update * 8)
        times.append(milliseconds {
            switch kind {
            case "today": tk1.show(next); _ = tk1.fitting(width: benchWidth)
            case "views": tk2.show(next); _ = tk2.fitting(width: benchWidth)
            case "today-tail":
                // TextKit 1 the way it could be used too: the tail replaced and the view's own layout read, with no second layout
                let (range, tail) = tailEdit(current, next)
                tk1.textStorage!.replaceCharacters(in: range, with: tail)
                tk1.layoutManager!.ensureLayout(for: tk1.textContainer!)
                _ = tk1.layoutManager!.usedRect(for: tk1.textContainer!)
            default:
                let (range, tail) = tailEdit(current, next)
                tk2.storage.replaceCharacters(in: range, with: tail)
                _ = tk2.fitting(width: benchWidth)
            }
        })
        current = next
    }
    print("stream \(kind), \(characters) characters at the start, \(current.length) at the end: an update \(String(format: "median %.2f ms, 95th %.2f, worst %.2f", percentile(times, 0.5), percentile(times, 0.95), times.max()!)) (200 updates)")
}
