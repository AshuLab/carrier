import Foundation

/// What a pane is running, for the icon of its row. Read from the command it was started with or the title its shell sets;
/// a sampler of the foreground process replaces that guess (docs/specs/terminal-sidebar-groups-and-status.md).
public enum TerminalProcess: CaseIterable, Sendable {
    case shell, pnpm, claude, git, swift, tail, ssh

    public init(running text: String?) {
        let program = text?.split(whereSeparator: \.isWhitespace).first.map { String($0.split(separator: "/").last ?? $0) }
        self = Self.allCases.first { $0.program == program } ?? .shell
    }

    private var program: String? {
        switch self {
        case .shell: nil
        case .pnpm: "pnpm"
        case .claude: "claude"
        case .git: "git"
        case .swift: "swift"
        case .tail: "tail"
        case .ssh: "ssh"
        }
    }

    public var icon: AppIcon {
        switch self {
        case .shell: .terminal
        case .pnpm: .package
        case .claude: .sparkles
        case .git: .gitBranch
        case .swift: .tool
        case .tail: .list
        case .ssh: .lock
        }
    }
}

extension TerminalPane {
    public var process: TerminalProcess { TerminalProcess(running: command ?? title) }
}

extension StandaloneTerminalSummary {
    /// Every split of the terminal, tab after tab: what the list opens under a terminal that has more than one.
    public var panes: [TerminalPane] { tabs.flatMap(\.orderedPanes) }
}
