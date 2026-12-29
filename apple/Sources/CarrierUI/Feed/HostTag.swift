import CarrierCore
import SwiftUI

/// A host's icon as the person gave it, or Carrier's mark for the default one.
public struct HostGlyph: View {
    private let icon: HostIcon
    private let size: CGFloat

    public init(icon: HostIcon, size: CGFloat = 16) {
        (self.icon, self.size) = (icon, size)
    }

    public var body: some View {
        if let app = icon.appIcon {
            Glyph(app, size: size)
        } else {
            #if os(macOS)
            Image(nsImage: BrandLogo.markImage(side: size)).renderingMode(.template)
            #else
            BrandMark().frame(width: size, height: size)
            #endif
        }
    }
}

/// The other host a session of a row lives on: its mark and name in a `Badge`.
public struct HostTag: View {
    private let place: HostPlace

    public init(_ place: HostPlace) { self.place = place }

    public var body: some View {
        Badge {
            HStack(spacing: Tokens.Space.s4) {
                HostGlyph(icon: place.icon, size: 11)
                Text(place.name).lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.chatReferenceOnHost(host: place.name))
    }
}

/// The mark of a handed-over row: the account's, or the host's when that host's list was not read and the account is not known.
public struct HandedOverMark: View {
    private let item: HandedOver
    private let host: String
    private let size: CGFloat

    public init(item: HandedOver, host: String, size: CGFloat) {
        (self.item, self.host, self.size) = (item, host, size)
    }

    public var body: some View {
        if let place = item.place, item.agent.isEmpty {
            HostGlyph(icon: place.icon, size: size)
        } else {
            AccountMark(account: item.agent, host: item.place?.id ?? host, size: size)
        }
    }
}
