import Foundation
import Testing

@testable import CarrierCore
@testable import CarrierUI

/// The iPhone draws the bundled SVGs itself (`SVGImage`, which reads only what `SVGSupport` lists). This runs on both platforms, so a file that needs more fails
/// where it is added, naming the file and what is not read, and not as an icon that comes out wrong on a phone.
@Suite struct SVGSupportTests {
    /// The folders of the sets the iPhone draws: the icon sets, the provider marks and Carrier's own.
    private static let folders = ["LucideIcons", "TablerIcons/outline", "TablerIcons/filled", "ProviderIcons", "Brand"]

    private static func files() -> [URL] {
        folders.flatMap { carrierResources.urls(forResourcesWithExtension: "svg", subdirectory: $0) ?? [] }
    }

    @Test func every_set_the_iphone_draws_is_found() {
        for folder in Self.folders {
            #expect((carrierResources.urls(forResourcesWithExtension: "svg", subdirectory: folder) ?? []).isEmpty == false, Comment(rawValue: folder))
        }
    }

    @Test func every_bundled_svg_uses_only_what_the_renderer_reads() throws {
        var problems: [String] = []
        for file in Self.files() {
            let reader = Reader(file: file.lastPathComponent)
            let parser = XMLParser(data: try Data(contentsOf: file))
            parser.delegate = reader
            if parser.parse() == false { reader.problems.append("is not well-formed XML: \(parser.parserError?.localizedDescription ?? "")") }
            problems += reader.problems.map { "\(file.deletingLastPathComponent().lastPathComponent)/\(file.lastPathComponent): \($0)" }
        }
        #expect(problems.isEmpty, Comment(rawValue: problems.joined(separator: "\n")))
    }

    /// The checker has to see what it is for: each of these is one the renderer would draw wrong.
    @Test func the_check_names_what_the_renderer_does_not_read() {
        func problems(_ svg: String) -> [String] {
            let reader = Reader(file: "x.svg")
            let parser = XMLParser(data: Data(svg.utf8))
            parser.delegate = reader
            parser.parse()
            return reader.problems
        }
        #expect(problems(#"<svg viewBox="0 0 24 24"><path d="M0 0L1 1"/></svg>"#).isEmpty)
        #expect(problems(#"<svg viewBox="0 0 24 24"><linearGradient id="a"/></svg>"#) == ["uses the element <linearGradient>"])
        #expect(problems(#"<svg viewBox="0 0 24 24"><path d="M0 0" transform="scale(2)"/></svg>"#) == ["uses the attribute transform on <path>"])
        #expect(problems(#"<svg viewBox="0 0 24 24"><path d="M0 0T1 1"/></svg>"#) == ["uses the path command T in <path d>"])
        #expect(problems(#"<svg viewBox="0 0 24 24"><path d="M0 0" fill="url(#a)"/></svg>"#) == ["uses the paint url(#a) on <path fill>"])
        #expect(problems(#"<svg viewBox="0 0 24 24"><circle cx="1" cy="1" r="1" pathLength="1"/></svg>"#) == ["uses the attribute pathLength on <circle>"])
    }

    /// Walks a file and says everything in it `SVGSupport` does not list.
    private final class Reader: NSObject, XMLParserDelegate {
        let file: String
        var problems: [String] = []

        init(file: String) { self.file = file }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            guard let element = SVGSupport.Element(rawValue: name) else {
                if SVGSupport.inertElements.contains(name) == false { problems.append("uses the element <\(name)>") }
                return
            }
            let known = SVGSupport.geometry[element, default: []].union(SVGSupport.Presentation.allCases.map(\.rawValue)).union(SVGSupport.inertAttributes[element, default: []])
            for (key, value) in attributes.sorted(by: { $0.key < $1.key }) {
                guard known.contains(key) else { problems.append("uses the attribute \(key) on <\(name)>"); continue }
                if (key == "fill" || key == "stroke") && SVGSupport.readsPaint(value) == false { problems.append("uses the paint \(value) on <\(name) \(key)>") }
                // an `e` is the exponent of a number, not a command
                if key == "d" {
                    for letter in value where letter.isLetter && letter != "e" && letter != "E" && SVGSupport.pathCommands.contains(letter) == false {
                        problems.append("uses the path command \(letter) in <\(name) d>")
                    }
                }
            }
        }
    }
}
