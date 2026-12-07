import CarrierCore
import CarrierUI
import SwiftUI

/// What a host whose projects could not be read says under its heading in the sheet that chooses where to work: a 40 pt tile with an orange symbol that says what the problem is,
/// a bold short title, one plain sentence that says what to do and names the host, and the button that does it at the trailing side (Reconnect for a host that does not answer, Try again
/// for the rest). A card of the sheet's own: `EmptyStateView` is a centred column, and this is a row in a card. The words come from `HostReadProblem`; the card is one element for VoiceOver
/// and does not announce itself, because every host that cannot be read draws one at once.
struct HostProblemCard: View {
    let problem: HostReadProblem
    /// The host's name as the person knows it.
    let host: String
    /// What the button does; the card keeps it disabled while it runs, so a second press does not start a second read.
    let act: () async -> Void
    @State private var working = false

    var body: some View {
        HStack(spacing: Tokens.Space.s14) {
            Glyph(problem.icon, size: 20)
                .foregroundStyle(.orange)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(.orange.opacity(0.14)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(problem.title()).scaledFont(13, weight: .semibold)
                Text(problem.line(host: host)).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Tokens.Space.s8)
            Button(problem.actionTitle()) {
                working = true
                Task {
                    await act()
                    working = false
                }
            }
            .buttonStyle(SecondaryCapsuleButtonStyle())
            .fixedSize()
            .disabled(working)
            .accessibilityLabel(problem.actionLabel(host: host))
        }
        .padding(.horizontal, Tokens.Space.s14)
        .padding(.vertical, Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsCard()
        .accessibilityElement(children: .contain)
    }
}
