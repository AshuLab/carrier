import Foundation

/// The host of a session a row names, when it is not the chat's own (docs/adr/server/0126). Only a host this device links (`id`) can be opened.
public struct HostPlace: Equatable, Sendable {
    /// The app's id of the host.
    public let id: String?
    public let name: String
    public let icon: HostIcon

    /// Nil for a session of the host `own`. With no `serverId` (a hand-over with no answer yet) `name` is what the agent wrote, and only a linked host answers to it.
    public init?(serverId: String?, name: String?, own: String, linked: [HostChoice], bundle: Bundle? = nil, locale: Locale = .current) {
        guard serverId != nil || name != nil else { return nil }
        let found = linked.first { host in serverId.map { host.serverId == $0 } ?? (host.name == name || host.serverId == name) }
        if let found {
            guard found.id != own else { return nil }
            (id, self.name, icon) = (found.id, found.name, found.icon)
        } else {
            guard serverId != nil else { return nil }
            (id, self.name, icon) = (nil, name ?? Copy.chatReferenceAnotherHost(bundle: bundle, locale: locale), .carrier)
        }
    }

    /// Whether there is somewhere to open: the chat's own host (nil) or a linked one.
    public static func opens(_ place: HostPlace?) -> Bool { place == nil || place?.id != nil }

    /// What the line over a message of another session says; `title` is that session's, when this device reads it.
    public static func sentFrom(_ place: HostPlace?, title: String?, fallback: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        guard let place else { return Copy.chatReferenceSentFrom(title: title ?? fallback, bundle: bundle, locale: locale) }
        guard place.id != nil else { return Copy.chatReferenceSentFromElsewhere(bundle: bundle, locale: locale) }
        guard let title else { return Copy.chatReferenceSentFromSessionOn(host: place.name, bundle: bundle, locale: locale) }
        return Copy.chatReferenceSentFromHost(title: title, host: place.name, bundle: bundle, locale: locale)
    }
}
