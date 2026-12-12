import Foundation

/// The first messages the person sent from the new session page, kept between runs so Up in an empty draft brings them back (an open session walks its
/// own conversation; the draft has none yet). Newest last, a message once, the last `limit` of them.
///
/// Only what the person typed is kept: the pasted texts and the paths of the files that went with a message are left out (a pasted log can be any size,
/// and the host sweeps a file's copy after a day), and a message longer than `longest` is not kept at all, as a cut one would come back as another message.
/// The list is state the app keeps and not a setting, like the per-session keys of `SessionMemoryKind`, so it is not one of `design/preferences.json`.
public struct NewSessionPrompts: Sendable {
    public static let key = "chat.newSessionPrompts"
    public static let limit = 50
    public static let longest = 4000
    public static let standard = NewSessionPrompts(defaults: .standard)

    // `UserDefaults` is documented thread-safe but the SDK does not say it is `Sendable`.
    nonisolated(unsafe) private let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public var recent: [String] { defaults.stringArray(forKey: Self.key) ?? [] }

    /// Adds a message that was sent (as the box made it: with its pasted texts and file paths, which are left out); one that is there already moves to the end.
    public func remember(_ message: String) {
        let typed = splitPastes(splitAttachments(message).text).text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.isEmpty == false, typed.count <= Self.longest else { return }
        var kept = recent.filter { $0 != typed }
        kept.append(typed)
        defaults.set(Array(kept.suffix(Self.limit)), forKey: Self.key)
    }
}
