import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A character of the box that stands for more than itself: `plainText` is what it is in the text the box holds.
class PlainTextAttachment: NSTextAttachment {
    let plainText: String

    init(plainText: String) {
        self.plainText = plainText
        super.init(data: nil, ofType: nil)
    }

    required init?(coder: NSCoder) { fatalError("an attachment of the box is not stored") }
}

/// A command in the text: its icon over a tint of its kind, then its name.
final class PillAttachment: PlainTextAttachment {
    /// Set for the pill of a reference, which a click may open the panel of.
    private(set) var reference: ReferencePill?

    init(_ command: ChatCommand) {
        super.init(plainText: "/\(command.name)")
        show(Self.image(for: command))
    }

    @MainActor init(_ pill: ReferencePill) {
        super.init(plainText: pill.reference.token)
        reference = pill
        show(Self.image(for: pill))
    }

    private func show(_ image: NSImage) {
        self.image = image
        bounds = CGRect(x: 0, y: -6, width: image.size.width, height: image.size.height)
    }

    required init?(coder: NSCoder) { fatalError("a pill is not stored") }

    static func image(for command: ChatCommand) -> NSImage {
        let tint = command.kind.nsColor
        let image = pill("/\(command.name)", font: NSFont.scaledMono(12, weight: .medium), tint: tint) {
            MainActor.assumeIsolated { IconImages.image(command.kind.symbol, bold: true).tinted(tint) }
        }
        image.accessibilityDescription = "\(command.kind.title()) \(command.name)"
        return image
    }

    /// A session wears the session icon in the accent; an agent, the mark and the colour the person gave its account.
    @MainActor static func image(for pill: ReferencePill) -> NSImage {
        let tint: NSColor
        let icon: NSImage
        if let agent = pill.reference.agent {
            let look = accountMarkLook(of: agent, identity: ProviderIdentityStore.shared.identity(of: agent), icon: nil)
            tint = NSColor(look.color?.color ?? AppTheme.shared.accent)
            icon = mark(look, tint: tint)
        } else {
            tint = NSColor(AppTheme.shared.accent)
            icon = IconImages.image(.message, bold: true).tinted(tint)
        }
        let image = Self.pill(pill.label, font: NSFont.scaled(12, weight: .medium), tint: tint, chevron: pill.editable) { icon }
        image.accessibilityDescription = pill.label
        return image
    }

    /// What `AccountMark` draws, as an image: `ImageRenderer` turns a tool's mark into a solid square.
    @MainActor private static func mark(_ look: AccountMarkLook, tint: NSColor) -> NSImage {
        if let symbol = look.symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) { return image.tinted(tint) }
        if look.initials.isEmpty, let image = ProviderMark.image(look.tool) { return image.tinted(tint) }
        let text = look.initials.isEmpty ? String(look.tool.prefix(1)).uppercased() : look.initials
        let letter = NSAttributedString(string: text, attributes: [.font: NSFont.scaled(10, weight: .bold), .foregroundColor: tint])
        return NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            letter.draw(at: NSPoint(x: rect.midX - letter.size().width / 2, y: rect.midY - letter.size().height / 2))
            return true
        }
    }

    /// With `chevron`, a small arrow at the end says that a click opens something.
    private static func pill(_ text: String, font: NSFont, tint: NSColor, chevron: Bool = false, symbol: @escaping () -> NSImage) -> NSImage {
        let name = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        let nameSize = name.size()
        let padding: CGFloat = 7, icon: CGFloat = 12, gap: CGFloat = 5, height: CGFloat = 20
        let arrow: CGFloat = chevron ? 8 + gap : 0
        let size = NSSize(width: ceil(padding + icon + gap + nameSize.width + arrow + padding), height: height)
        return NSImage(size: size, flipped: false) { rect in
            let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            tint.withAlphaComponent(0.2).setFill()
            shape.fill()
            tint.withAlphaComponent(0.5).setStroke()
            shape.stroke()
            let fit = NSSize(width: 12, height: 12)
            symbol().draw(in: NSRect(x: padding + (icon - fit.width) / 2, y: (height - fit.height) / 2, width: fit.width, height: fit.height))
            name.draw(at: NSPoint(x: padding + icon + gap, y: (height - nameSize.height) / 2))
            if chevron {
                let mark = MainActor.assumeIsolated { IconImages.image(.chevronDown, bold: true).tinted(.secondaryLabelColor) }
                mark.draw(in: NSRect(x: padding + icon + gap + nameSize.width + gap, y: (height - 8) / 2, width: 8, height: 8))
            }
            return true
        }
    }
}

/// A reference as its pill shows it: a session's current title; an agent's name with the model and reasoning it will run with.
struct ReferencePill: Equatable {
    let reference: MessageReference
    let label: String
    /// In the box, where a click on an agent's tag changes its model and reasoning.
    var editable = false
}

@MainActor func referencePills(_ references: [MessageReference], catalog: ReferenceCatalog, editable: Bool = false) -> [ReferencePill] {
    references.map { reference in
        if let agent = reference.agent {
            let summary = catalog.offers[agent].map { AgentTuning(offer: $0, reference: reference).summary } ?? ""
            let name = ProviderIdentityStore.shared.shortName(of: agent)
            return ReferencePill(reference: reference, label: summary.isEmpty ? name : "\(name)  \(summary)", editable: editable)
        }
        let title = reference.sessionId.flatMap { catalog.title(of: $0) } ?? String(reference.token.dropFirst())
        return ReferencePill(reference: reference, label: title.count > 48 ? String(title.prefix(47)) + "…" : title)
    }
}

/// The session a tag's link opens, nil for any other link.
func sessionOfLink(_ url: URL) -> String? {
    url.scheme == "carrier-session" ? String(url.absoluteString.dropFirst("carrier-session:".count)) : nil
}
