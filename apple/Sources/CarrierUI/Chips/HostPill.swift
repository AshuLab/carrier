#if os(macOS)
import CarrierCore
import SwiftUI

/// A host's name with its icon in a small grey capsule, at the end of a session row's second line, so a list that mixes hosts says where each session lives. This Mac's rows have none (it is "here").
/// A host that does not answer is a warning badge. Otherwise it is a `.subtle` one: its fill follows the row's state, so it does not shout on the selected row.
public struct HostPill: View {
    let icon: Image
    let name: String
    let answering: Bool
    /// The widest the name goes before it ends in an ellipsis.
    private static let nameWidth: CGFloat = 96

    public init(icon: Image, name: String, answering: Bool = true) {
        self.icon = icon
        self.name = name
        self.answering = answering
    }

    public var body: some View {
        // a host that does not answer is a state, so it takes the warning tone; the others are a quiet fact that follows the row
        Badge(tone: answering ? .neutral : .warning, style: answering ? .subtle : .soft, size: .small) {
            HStack(spacing: Tokens.Space.s3) {
                icon.accessibilityHidden(true)
                Text(name).lineLimit(1).truncationMode(.tail).frame(maxWidth: Self.nameWidth, alignment: .leading).fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize()
    }
}
#endif
