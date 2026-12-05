import Foundation

/// The icon a person gives a server of another Mac, to tell it apart in the Remote Hosts list and in the tag of its sessions. `carrier` is the app's mark and the
/// default; the others are icons the app already has.
public enum HostIcon: String, Codable, CaseIterable, Sendable {
    case carrier, desktop, server, home, cloud, chip, drive, terminal

    /// The app's icon that draws it; nil for the Carrier mark, which is its own image.
    public var appIcon: AppIcon? {
        switch self {
        case .carrier: nil
        case .desktop: .desktop
        case .server: .server
        case .home: .home
        case .cloud: .cloud
        case .chip: .cpu
        case .drive: .harddrive
        case .terminal: .squareTerminal
        }
    }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .carrier: Copy.serversIconCarrier(bundle: bundle, locale: locale)
        case .desktop: Copy.serversIconDesktop(bundle: bundle, locale: locale)
        case .server: Copy.serversIconServer(bundle: bundle, locale: locale)
        case .home: Copy.serversIconHome(bundle: bundle, locale: locale)
        case .cloud: Copy.serversIconCloud(bundle: bundle, locale: locale)
        case .chip: Copy.serversIconChip(bundle: bundle, locale: locale)
        case .drive: Copy.serversIconDrive(bundle: bundle, locale: locale)
        case .terminal: Copy.serversIconTerminal(bundle: bundle, locale: locale)
        }
    }
}
