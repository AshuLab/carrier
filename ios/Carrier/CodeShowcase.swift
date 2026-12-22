import CarrierCore
import CarrierUI
import SwiftUI

/// Fixture mode's showcase of the pieces that draw code (a block of an agent's message, a file's text, a file's diff), reached from the Remote Hosts tab's last rows; not a product screen.
/// `--fixture-code-at <block|long|file|diff>` scrolls to that section, for a screenshot. The two toggles are the person's Wrap long lines and Line numbers settings, to see the pieces both ways.
struct CodeShowcase: View {
    struct Route: Hashable {}

    @AppStorage(Preference.appearanceMonoWrap) private var wrap
    @AppStorage(Preference.appearanceMonoLineNumbers) private var numbers
    @State private var style = DiffStyle.unified

    private static let swift = """
    import Foundation

    /// A line too long for the phone: let people = ["Ada", "Grace", "Edsger", "Barbara", "Donald", "Margaret", "Alan", "Frances"].map { $0.uppercased() }
    struct Greeter {
        let name: String

        func greet(times: Int) -> String {
            var out = ""
            for index in 0..<times {
                out += "Hello, \\(name) #\\(index)\\n"
            }
            return out
        }
    }
    """

    private static let shell = "$ pnpm install\n$ pnpm test --filter carrier\nTests passed: 412"

    /// More than the block shows before it folds.
    private static let long = (1...40).map { "let value\($0) = compute(\($0))" }.joined(separator: "\n")

    private static let diff = """
    diff --git a/Greeter.swift b/Greeter.swift
    --- a/Greeter.swift
    +++ b/Greeter.swift
    @@ -3,5 +3,6 @@ struct Greeter {
         let name: String
    -    func greet() -> String { "Hello, \\(name)" }
    +    func greet(times: Int) -> String {
    +        String(repeating: "Hello, \\(name)\\n", count: times)
    +    }
     }
    """

    /// The text of a file of 5000 lines: the piece lays out the rows that are on screen, not all of them.
    private static let file = codeLines((1...5_000).map { "let value\($0) = compute(\($0)) // a line of a long file, with a comment that goes past the edge of the phone" }.joined(separator: "\n"), path: "Big.swift")

    /// Rows of a file's diff (`+` added, `-` removed, `@` a hunk, a space for context), as the host sends them.
    private static let rows: [DiffRow] = {
        let lines = [
            "@@ -3,5 +3,6 @@ struct Greeter {", "     let name: String", "     ", "-    func greet() -> String { \"Hello, \\(name)\" }",
            "+    func greet(times: Int) -> String {", "+        String(repeating: \"Hello, \\(name)\\n\", count: times)  // a long line, too long for the phone's width", "+    }", "     ",
            "@@ -20,3 +21,3 @@", "     func farewell() {", "-        print(\"Bye\")", "+        print(\"Bye, \\(name)\")", "     }",
        ].map { ["sign": String($0.prefix(1)), "text": $0.hasPrefix("@") ? $0 : String($0.dropFirst())] }
        let decoded = try? JSONDecoder().decode([ExecEvent.DiffLine].self, from: JSONSerialization.data(withJSONObject: lines))
        return cardDiff(decoded)?.rows ?? []
    }()

    var body: some View {
        let monospace = MonospaceStyle.shared.settings
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                    Toggle("Wrap long lines", isOn: $wrap)
                    Toggle("Line numbers", isOn: $numbers)
                    section("Code block", id: "block") {
                        CodeBlockView(language: "swift", file: "Greeter.swift", code: Self.swift)
                        CodeBlockView(language: "bash", code: Self.shell)
                        CodeBlockView(language: nil, code: Self.long).id("long")
                        CodeBlockView(language: "diff", code: Self.diff)
                    }
                    section("A file's text", id: "file") {
                        CodeView(lines: Self.file, monospace: monospace).frame(height: 320).clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
                    }
                    section("A file's diff", id: "diff") {
                        Picker("Style", selection: $style) { ForEach(DiffStyle.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                        FileDiffView(rows: Self.rows, style: style, monospace: monospace).frame(height: 260).clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .task {
                let arguments = CommandLine.arguments
                if let at = arguments.firstIndex(of: "--fixture-code-at"), arguments.indices.contains(at + 1) { proxy.scrollTo(arguments[at + 1], anchor: .top) }
            }
        }
        .environment(\.solidSurfaces, true) // as in the chat's feed
        .themedWindowBackground()
        .navigationTitle("Code and diffs")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(_ title: String, id: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(title).scaledFont(13, weight: .semibold).foregroundStyle(.secondary)
            content()
        }
        .id(id)
    }
}
