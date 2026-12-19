#if os(iOS)
import CarrierCore
import Testing
import UIKit

@testable import CarrierUI

/// What each kind of Markdown block becomes on the phone: the text a person reads and selects, and the pieces that stand apart from it.
@MainActor @Suite struct PhoneMarkdownTests {
    private let style = PhoneMarkdownStyle(size: 16, accent: RGBA(red: 0.1, green: 0.4, blue: 0.9, alpha: 1), dark: false)

    /// The first text of a message, or its last (what follows a rule, as the footnotes do).
    private func text(_ markdown: String, last: Bool = false) -> NSAttributedString {
        let texts = style.segments(of: markdownBlocks(markdown)).compactMap { segment -> NSAttributedString? in
            if case .text(let made) = segment { made } else { nil }
        }
        return (last ? texts.last : texts.first) ?? NSAttributedString()
    }

    private func has(_ key: NSAttributedString.Key, in string: NSAttributedString) -> Bool {
        var found = false
        string.enumerateAttribute(key, in: NSRange(location: 0, length: string.length)) { value, _, stop in
            if value != nil { found = true; stop.pointee = true }
        }
        return found
    }

    @Test func a_bullet_is_a_marker_and_a_tab_before_its_text_which_hangs() {
        let made = text("- one\n- two")
        #expect(made.string == "•\tone\n•\ttwo")
        let style = made.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        #expect((style?.headIndent ?? 0) > (style?.firstLineHeadIndent ?? 0))
    }

    @Test func a_numbered_item_keeps_its_number() {
        #expect(text("3. third").string == "3.\tthird")
    }

    @Test func a_task_is_a_box_that_is_not_text() {
        let open = text("- [ ] todo")
        let done = text("- [x] done")
        #expect(has(.attachment, in: open) && has(.attachment, in: done))
        #expect(has(.ornament, in: open))
    }

    @Test func a_heading_is_larger_and_heavier_than_a_line() throws {
        let made = text("# Title\n\nbody")
        let heading = try #require(made.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let body = try #require(made.attribute(.font, at: made.length - 1, effectiveRange: nil) as? UIFont)
        #expect(heading.pointSize > body.pointSize)
    }

    @Test func a_link_gets_a_chip_an_arrow_that_cannot_be_copied_and_its_address() {
        let made = text("see [docs](https://example.com)")
        #expect(has(.link, in: made) && has(.chipFill, in: made))
        let arrow = (made.string as NSString).range(of: "\u{2197}", options: .literal)
        #expect(arrow.location != NSNotFound)
        #expect(made.attribute(.ornament, at: arrow.location, effectiveRange: nil) as? Bool == true)
    }

    @Test func inline_code_is_a_chip_in_a_monospaced_font() throws {
        let made = text("run `pnpm test` now")
        let at = (made.string as NSString).range(of: "pnpm test").location
        #expect(made.attribute(.chipFill, at: at, effectiveRange: nil) != nil)
        let font = try #require(made.attribute(.font, at: at, effectiveRange: nil) as? UIFont)
        #expect(font.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
    }

    @Test func a_chip_is_one_box_with_its_air_and_arrow_and_two_chips_are_two() {
        let made = text("a `one` b [two](https://example.com) `three`")
        func box(of word: String) -> Int? {
            made.attribute(.chipBox, at: (made.string as NSString).range(of: word).location, effectiveRange: nil) as? Int
        }
        // the air before a chip, its words and what follows them are the same box: the one drawn
        var range = NSRange()
        let at = (made.string as NSString).range(of: "one").location
        _ = made.attribute(.chipBox, at: at, longestEffectiveRange: &range, in: NSRange(location: 0, length: made.length))
        #expect(made.attributedSubstring(from: range).string.trimmingCharacters(in: CharacterSet(charactersIn: "\u{00A0}")) == "one")
        #expect(box(of: "one") != nil && box(of: "one") != box(of: "two") && box(of: "two") != box(of: "three"))
        // the text between chips is no box
        #expect(made.attribute(.chipBox, at: (made.string as NSString).range(of: " b ").location + 1, effectiveRange: nil) == nil)
    }

    @Test func a_footnote_is_numbered_and_smaller() throws {
        let made = text("body[^1]\n\n[^1]: the note", last: true)
        let note = (made.string as NSString).range(of: "1. the note")
        #expect(note.location != NSNotFound)
        let font = try #require(made.attribute(.font, at: note.location, effectiveRange: nil) as? UIFont)
        let body = try #require(text("body").attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        #expect(font.pointSize < body.pointSize)
    }

    @Test func code_tables_formulas_and_rules_stand_apart_from_the_text() {
        let made = style.segments(of: markdownBlocks("before\n\n```swift\nlet a = 1\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n---\n\nafter"))
        var kinds: [String] = []
        for segment in made {
            switch segment {
            case .text: kinds.append("text")
            case .block(.code): kinds.append("code")
            case .block(.table): kinds.append("table")
            case .block(.rule): kinds.append("rule")
            default: kinds.append("other")
            }
        }
        #expect(kinds == ["text", "code", "table", "rule", "text"])
    }

    @Test func a_quote_holds_its_own_segments_and_reads_quieter() throws {
        let made = style.segments(of: markdownBlocks("> said **this**"))
        guard case .quote(let inside) = try #require(made.first), case .text(let said) = try #require(inside.first) else {
            Issue.record("a quote did not hold its text")
            return
        }
        #expect(said.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == UIColor.secondaryLabel)
    }

    @Test func a_message_that_ended_is_made_once() {
        let memory = PhoneMarkdownMemory(capacity: 8)
        _ = memory.segments(of: "one **two**", ended: true, style: style)
        _ = memory.segments(of: "one **two**", ended: true, style: style)
        #expect(memory.makes == 1)
        _ = memory.segments(of: "one **two**", ended: false, style: style)
        #expect(memory.makes == 1)
    }
}
#endif
