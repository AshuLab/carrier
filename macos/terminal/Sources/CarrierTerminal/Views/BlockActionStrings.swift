import AppKit

/// The words of the block controls, which the host supplies so they follow its language: each is the menu item's title, the button's tooltip and its
/// accessibility label. The defaults are English.
public struct BlockActionStrings: Equatable, Sendable {
    public var copyCommand = "Copy Command"
    public var copyOutput = "Copy Output"
    public var selectOutput = "Select Output"
    public var runAgain = "Run Again"
    /// The bar's button that opens the block's menu.
    public var more = "More"
    /// The pinned command's button that folds it.
    public var foldPinnedCommand = "Fold the Pinned Command"
    /// `StopButton`'s title and its tooltip.
    public var stop = "Stop"
    public var stopHelp = "Send Ctrl+C to stop the command"

    public init() {}

    public init(
        copyCommand: String, copyOutput: String, selectOutput: String, runAgain: String, more: String, foldPinnedCommand: String,
        stop: String, stopHelp: String
    ) {
        self.copyCommand = copyCommand
        self.copyOutput = copyOutput
        self.selectOutput = selectOutput
        self.runAgain = runAgain
        self.more = more
        self.foldPinnedCommand = foldPinnedCommand
        self.stop = stop
        self.stopHelp = stopHelp
    }

    /// The words of one action.
    public func title(of action: BlockAction) -> String {
        switch action {
        case .copyCommand: copyCommand
        case .copyOutput: copyOutput
        case .selectOutput: selectOutput
        case .runAgain: runAgain
        }
    }
}

/// Where the block controls put the text they copy. A host with its own clipboard rules (a marker for clipboard managers, say) passes its own.
@MainActor public protocol BlockPasteboard {
    func copy(_ text: String)
}

/// The system's general pasteboard: the default.
public struct GeneralPasteboard: BlockPasteboard {
    nonisolated public init() {}

    public func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
