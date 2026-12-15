import AppKit

// The rows of a made-up conversation: what the lists draw. Kinds and heights are the app's (a bubble, a card of tool calls, a message of paragraphs, a block of code,
// a notice), deterministic so every run of every list has the same rows. Two profiles: `fixture` is the long-transcript fixture's shape (a short message, two tool
// calls, a short answer, over and over), `varied` is a session with messages of every length, which is the case where an estimated height is most wrong.

enum Kind { case user, tools, agent, code, notice }

struct Row: Identifiable {
    let id: Int
    let kind: Kind
    let lines: [String]
    /// The text of an agent's message, drawn by an `NSTextView` (the app's `MarkdownText`) and measured by the shared layout.
    let attributed: NSAttributedString?
    /// For the row that is being written: its text lives here and only the row's own view reads it.
    var stream: StreamState? = nil
    var text: String { lines.joined(separator: "\n") }
}

@MainActor @Observable final class StreamState {
    var text: NSAttributedString
    init(_ text: NSAttributedString) { self.text = text }
}

struct Rng {
    var state: UInt64
    mutating func next() -> Int { state = state &* 6364136223846793005 &+ 1442695040888963407; return Int(state >> 33) }
    mutating func int(_ range: ClosedRange<Int>) -> Int { range.lowerBound + next() % (range.count) }
}

let words = "the session reads module guard redirect config token expires first render status route test passes fails check the file and edit it so that older events stay where they are while the list grows at its top".split(separator: " ").map(String.init)

func sentence(_ rng: inout Rng, _ count: Int) -> String {
    (0..<count).map { _ in words[rng.next() % words.count] }.joined(separator: " ")
}

func agentText(paragraphs: Int, words count: ClosedRange<Int>, _ rng: inout Rng) -> NSAttributedString {
    let out = NSMutableAttributedString()
    let style = NSMutableParagraphStyle()
    style.lineSpacing = 2
    style.paragraphSpacing = 8
    for p in 0..<paragraphs {
        let text = sentence(&rng, rng.int(count)).capitalized + "."
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]
        out.append(NSAttributedString(string: text + (p == paragraphs - 1 ? "" : "\n"), attributes: attributes))
        // an inline code run, like the app's boxes (only its font and colour count for the layout)
        if let r = (out.string as NSString).range(of: "guard", options: [], range: NSRange(location: out.length - text.count, length: text.count)) as NSRange?, r.location != NSNotFound {
            out.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), .backgroundColor: NSColor.quaternaryLabelColor], range: r)
        }
    }
    return out
}

enum Profile: String { case fixture, varied }

func makeRows(_ count: Int, _ profile: Profile, seed: UInt64 = 42) -> [Row] {
    var rng = Rng(state: seed)
    var rows: [Row] = []
    for id in 0..<count {
        switch profile {
        case .fixture:
            switch id % 3 {
            case 0: rows.append(Row(id: id, kind: .user, lines: ["Round \(id / 3 + 1): look at module \(id / 3) and tell me what to change."], attributed: nil))
            case 1: rows.append(Row(id: id, kind: .tools, lines: ["Read src/module\(id / 3).ts", "Bash pnpm test module\(id / 3)"], attributed: nil))
            default: rows.append(Row(id: id, kind: .agent, lines: [], attributed: agentText(paragraphs: 4, words: 6...14, &rng)))
            }
        case .varied:
            let roll = rng.int(0...99)
            switch roll {
            case 0..<25: rows.append(Row(id: id, kind: .user, lines: [sentence(&rng, rng.int(4...60))], attributed: nil))
            case 25..<55: rows.append(Row(id: id, kind: .tools, lines: (0..<rng.int(1...8)).map { _ in "Bash " + sentence(&rng, rng.int(2...6)) }, attributed: nil))
            case 55..<90: rows.append(Row(id: id, kind: .agent, lines: [], attributed: agentText(paragraphs: rng.int(1...10), words: 12...70, &rng)))
            case 90..<97: rows.append(Row(id: id, kind: .code, lines: (0..<rng.int(3...40)).map { _ in "let \(words[rng.next() % words.count]) = \(rng.int(0...999))" }, attributed: nil))
            default: rows.append(Row(id: id, kind: .notice, lines: ["Context cleared"], attributed: nil))
            }
        }
    }
    return rows
}
