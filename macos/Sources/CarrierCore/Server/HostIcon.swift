import Foundation

/// The icon a person gives a host, to tell it apart in the Remote Hosts list, in the tag of its sessions and in the sidebar. `carrier` is the app's mark and the default; the other
/// 23 are icons the app already has, so the picker is three full rows of eight with its Auto cell. The raw values are stored in `servers.json` (`ServerRecord.icon`): a case is never renamed
/// or removed, and the order here is the order both pickers draw.
public enum HostIcon: String, Codable, CaseIterable, Sendable {
    case carrier
    // machines
    case desktop, keyboard, server, stack, chip, drive, terminal
    // places
    case home, cloud, world
    // what it is for
    case code, book, tool, package, cube
    case bolt, star, flag, sparkles, brain, robot, shield, branch

    /// The app's icon that draws it; nil for the Carrier mark, which is its own image.
    public var appIcon: AppIcon? {
        switch self {
        case .carrier: nil
        case .desktop: .desktop
        case .keyboard: .keyboard
        case .server: .server
        case .stack: .stack
        case .chip: .cpu
        case .drive: .harddrive
        case .terminal: .squareTerminal
        case .home: .home
        case .cloud: .cloud
        case .world: .world
        case .code: .code
        case .book: .book
        case .tool: .tool
        case .package: .package
        case .cube: .cube
        case .bolt: .bolt
        case .star: .star
        case .flag: .flag
        case .sparkles: .sparkles
        case .brain: .brain
        case .robot: .robot
        case .shield: .shieldCheck
        case .branch: .gitBranch
        }
    }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .carrier: Copy.serversIconCarrier(bundle: bundle, locale: locale)
        case .desktop: Copy.serversIconDesktop(bundle: bundle, locale: locale)
        case .keyboard: Copy.serversIconKeyboard(bundle: bundle, locale: locale)
        case .server: Copy.serversIconServer(bundle: bundle, locale: locale)
        case .stack: Copy.serversIconStack(bundle: bundle, locale: locale)
        case .chip: Copy.serversIconChip(bundle: bundle, locale: locale)
        case .drive: Copy.serversIconDrive(bundle: bundle, locale: locale)
        case .terminal: Copy.serversIconTerminal(bundle: bundle, locale: locale)
        case .home: Copy.serversIconHome(bundle: bundle, locale: locale)
        case .cloud: Copy.serversIconCloud(bundle: bundle, locale: locale)
        case .world: Copy.serversIconWorld(bundle: bundle, locale: locale)
        case .code: Copy.serversIconCode(bundle: bundle, locale: locale)
        case .book: Copy.serversIconBook(bundle: bundle, locale: locale)
        case .tool: Copy.serversIconTool(bundle: bundle, locale: locale)
        case .package: Copy.serversIconPackage(bundle: bundle, locale: locale)
        case .cube: Copy.serversIconCube(bundle: bundle, locale: locale)
        case .bolt: Copy.serversIconBolt(bundle: bundle, locale: locale)
        case .star: Copy.serversIconStar(bundle: bundle, locale: locale)
        case .flag: Copy.serversIconFlag(bundle: bundle, locale: locale)
        case .sparkles: Copy.serversIconSparkles(bundle: bundle, locale: locale)
        case .brain: Copy.serversIconBrain(bundle: bundle, locale: locale)
        case .robot: Copy.serversIconRobot(bundle: bundle, locale: locale)
        case .shield: Copy.serversIconShield(bundle: bundle, locale: locale)
        case .branch: Copy.serversIconBranch(bundle: bundle, locale: locale)
        }
    }
}
