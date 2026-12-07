import CarrierCore
import SwiftUI

/// A host's name with its icon in a small grey capsule, at the end of a session row's second line, so a list that mixes hosts says where each session lives. This Mac's rows have none (it is "here").
/// A host that does not answer wears its name in the attention colour. The capsule's fill follows the row's state as `SessionProcessMark`'s does, so it does not shout on the selected row.
public struct HostPill: View {
    let icon: Image
    let name: String
    let answering: Bool
    @Environment(\.rowState) private var state

    /// The widest the name goes before it ends in an ellipsis.
    private static let nameWidth: CGFloat = 96

    public init(icon: Image, name: String, answering: Bool = true) {
        self.icon = icon
        self.name = name
        self.answering = answering
    }

    private var fill: Color {
        switch state {
        case .resting: Color.primary.opacity(0.08)
        case .hovered: Color.primary.opacity(0.13)
        case .selected: Color.white.opacity(0.14)
        }
    }

    private var words: Color {
        if answering == false { return Color(Tokens.Status.attention) }
        return state == .selected ? Color.white.opacity(0.72) : .secondary
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s3) {
            icon.accessibilityHidden(true)
            Text(name).scaledFont(10.5, weight: .medium).lineLimit(1).truncationMode(.tail).frame(maxWidth: Self.nameWidth, alignment: .leading).fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(words)
        .padding(.horizontal, Tokens.Space.s6).frame(height: 15)
        .background(Capsule().fill(fill))
        .fixedSize()
    }
}
