import Foundation

// The GitHub identity the engine acts as: `orchestratorProfile` of `engine.json`, one of the file's `profiles`. Left out of the file it is the
// author's profile, so choosing the default removes the key. The choice is sent as `EngineConfigChange.orchestratorProfile`: the engine writes the file and runs on it.

public struct EngineIdentity: Equatable {
    /// The title of the choice that removes the key
    public static func defaultTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.identitiesReadsAsDefault(bundle: bundle, locale: locale) }

    /// The names `profiles` declares, in order
    public let declared: [String]
    /// `orchestratorProfile` when it is not the author's profile; nil when it is left out or the same as the author's
    public let current: String?

    public init(config: EngineSettings) {
        declared = config.profiles.keys.sorted()
        // the server fills in the author's profile when the file leaves the key out (ADR 0021), so the same name reads as the default: both run as that profile, and choosing the default takes the key out
        current = config.orchestratorProfile == config.agents.author?.profile ? nil : config.orchestratorProfile
    }

    /// The profile the file names without declaring it: it stays on the list, so opening the page never changes it.
    public var undeclared: String? { current.flatMap { declared.contains($0) ? nil : $0 } }

    /// The profiles the choice lists after the default.
    public var choices: [String] { declared + (undeclared.map { [$0] } ?? []) }

    /// What the choice lists: the default (nil, which takes the key out) first, then `choices`. With no file to read it is the default alone.
    public static func options(_ identity: EngineIdentity?, bundle: Bundle? = nil, locale: Locale = .current) -> [(value: String?, title: String)] {
        [(value: nil, title: defaultTitle(bundle: bundle, locale: locale))] + (identity?.choices ?? []).map { (value: $0, title: $0) }
    }
}
