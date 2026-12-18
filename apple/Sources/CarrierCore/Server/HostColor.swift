import Foundation

/// The colors a person gives a host in the sidebar (`hostColors(_:)`): a name, never a free color, drawn in the steps `design/tokens.json` gives each hue. The cases are in the order the popover
/// draws them, around the hue wheel and then the muted ones, so with its no-color cell the picker is two full rows of eight. The 13 names an account has (`AccountColor`, the vocabulary of
/// `providers.json` and of the engine's schema) keep their raw values here, and `lime` and `fuchsia` are the host's own: `AccountColor` is not extended for them. The raw values are stored in
/// the `sidebar.hostColors` preference, so a case is never renamed or removed.
public enum HostColor: String, CaseIterable, Codable, Sendable {
    case red, orange, yellow, lime, green, teal, blue
    case purple, fuchsia, pink, mint, cyan, indigo, brown, gray

    /// The color's name as the person reads it: an account's words for the 13 they share, the host's own for the other two.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .red: AccountColor.red.title(bundle: bundle, locale: locale)
        case .orange: AccountColor.orange.title(bundle: bundle, locale: locale)
        case .yellow: AccountColor.yellow.title(bundle: bundle, locale: locale)
        case .lime: Copy.hostColorLime(bundle: bundle, locale: locale)
        case .green: AccountColor.green.title(bundle: bundle, locale: locale)
        case .teal: AccountColor.teal.title(bundle: bundle, locale: locale)
        case .blue: AccountColor.blue.title(bundle: bundle, locale: locale)
        case .purple: AccountColor.purple.title(bundle: bundle, locale: locale)
        case .fuchsia: Copy.hostColorFuchsia(bundle: bundle, locale: locale)
        case .pink: AccountColor.pink.title(bundle: bundle, locale: locale)
        case .mint: AccountColor.mint.title(bundle: bundle, locale: locale)
        case .cyan: AccountColor.cyan.title(bundle: bundle, locale: locale)
        case .indigo: AccountColor.indigo.title(bundle: bundle, locale: locale)
        case .brown: AccountColor.brown.title(bundle: bundle, locale: locale)
        case .gray: AccountColor.gray.title(bundle: bundle, locale: locale)
        }
    }
}
