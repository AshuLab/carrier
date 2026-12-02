import Foundation

/// The first messages the person sent from the new session page, kept between runs so Up in an empty draft brings them back (an open session walks its
/// own conversation; the draft has none yet). Newest last, a message once, the last `limit` of them.
public struct NewSessionPrompts: Sendable {
    public static let key = "chat.newSessionPrompts"
    public static let limit = 50
    public static let standard = NewSessionPrompts(defaults: .standard)

    // `UserDefaults` is documented thread-safe but the SDK does not say it is `Sendable`.
    nonisolated(unsafe) private let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public var recent: [String] { defaults.stringArray(forKey: Self.key) ?? [] }

    /// Adds a message that was sent; one that is there already moves to the end.
    public func remember(_ message: String) {
        let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message.isEmpty == false else { return }
        var kept = recent.filter { $0 != message }
        kept.append(message)
        defaults.set(Array(kept.suffix(Self.limit)), forKey: Self.key)
    }
}
