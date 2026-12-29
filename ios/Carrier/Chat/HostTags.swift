import CarrierCore
import CarrierUI
import SwiftUI

/// The hosts the box's message names, as their tags over the field, which cannot draw one among its words.
struct HostTags: View {
    let hosts: [MessageReference]
    let catalog: ReferenceCatalog

    var body: some View {
        FlowLayout(spacing: Tokens.Space.s8) {
            ForEach(hosts, id: \.token) { reference in
                let tag = catalog.hostTag(reference)
                Badge(tone: .accent) {
                    HStack(spacing: Tokens.Space.s4) {
                        HostGlyph(icon: tag.icon, size: 12)
                        Text(tag.name).lineLimit(1)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Copy.chatSuggestionsHost())
                .accessibilityValue(tag.name)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The words of a sent message with each host they name as its tag: its icon and name in place of the token.
struct HostTaggedText: View {
    let words: String
    let hosts: [MessageReference]
    let host: String
    @Environment(\.pieceTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 13

    var body: some View {
        parts.reduce(Text(verbatim: "")) { said, part in
            guard let reference = part.host else { return Text("\(said)\(Text(verbatim: part.words))") }
            let tag = ReferenceCatalog.of(host).hostTag(reference)
            var name = AttributedString("\u{00A0}\(tag.name)\u{00A0}")
            name.backgroundColor = theme.accent.opacity(0.22)
            return Text("\(said)\(Text(mark(tag.icon)).foregroundStyle(theme.accent))\(Text(name).fontWeight(.semibold))")
        }
    }

    /// What VoiceOver reads: each tag said as what it is.
    @MainActor static func spoken(_ words: String, hosts: [MessageReference], host: String) -> String {
        split(words, hosts: hosts).map { part in
            part.host.map { "\(Copy.chatSuggestionsHost()) \(ReferenceCatalog.of(host).hostTag($0).name)" } ?? part.words
        }.joined()
    }

    private var parts: [(words: String, host: MessageReference?)] { Self.split(words, hosts: hosts) }

    private static func split(_ words: String, hosts: [MessageReference]) -> [(words: String, host: MessageReference?)] {
        let all = words as NSString
        var parts: [(words: String, host: MessageReference?)] = []
        var from = 0
        for span in referenceSpans(in: words, among: hosts) {
            parts.append((all.substring(with: NSRange(location: from, length: span.range.location - from)), nil))
            parts.append((all.substring(with: span.range), span.reference))
            from = NSMaxRange(span.range)
        }
        return parts + [(all.substring(from: from), nil)]
    }

    private func mark(_ icon: HostIcon) -> Image {
        let source = icon.appIcon.map { IconImages.image($0, set: theme.iconSet, weight: theme.iconWeight, bold: true, pointSize: side) } ?? BrandMark.image ?? UIImage()
        let size = CGSize(width: side, height: side)
        return Image(uiImage: UIGraphicsImageRenderer(size: size).image { _ in source.draw(in: CGRect(origin: .zero, size: size)) }.withRenderingMode(.alwaysTemplate))
    }
}
