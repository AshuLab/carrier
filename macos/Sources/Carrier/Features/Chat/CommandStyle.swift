import AppKit
import CarrierCore

/// How each kind of command looks wherever it shows (the list, the pill in the text): its colour in AppKit; its icon and name are `CarrierCore`'s, so a skill and
/// a command of the provider are told apart at a glance.
extension ChatCommand.Kind {
    var nsColor: NSColor { self == .skill ? .systemPurple : .systemTeal }
}
