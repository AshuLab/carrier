import AppKit
import CarrierCore

extension StatusHeaderView {
    /// The menu's heading as the connection says it: its words, and a dot grey while Carrier is stopped, blue while it runs and yellow when it needs a look.
    func show(_ status: (title: String, detail: String?, tone: ConnectionState.MenuTone)) {
        let dot: NSColor =
            switch status.tone {
            case .stopped: .tertiaryLabelColor
            case .running: .systemBlue
            case .attention: .attention
            }
        show(title: status.title, detail: status.detail, dot: dot)
    }
}
