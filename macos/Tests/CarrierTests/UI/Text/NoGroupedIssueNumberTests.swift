import Foundation
import Testing

/// `Text("#\(number)")` is a `LocalizedStringKey`, which writes 2244 as "2,244" or "2.244": an issue number goes in `Text(verbatim:)`.
@Suite struct NoGroupedIssueNumber {
    @Test func noViewWritesAnIssueNumberAsALocalizedKey() throws {
        let paths = testPaths()
        let grouped = try NSRegularExpression(pattern: ##"(Text|Label|Button)\("[^"]*#\\\("##)
        let found = try [paths.sources, paths.appleSources].flatMap { try swiftFiles(under: $0, minimum: 100) }.filter { file in
            let text = try String(contentsOf: file, encoding: .utf8)
            return grouped.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }
        #expect(found.isEmpty, "Use Text(verbatim:): \(found.map(\.lastPathComponent))")
    }
}
