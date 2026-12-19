import CarrierCore
import CarrierUI
import SwiftUI

/// Where the conversation is drawn. The feed (the agent's steps, its tools, the cards) comes later, drawn with the pieces the component unification is moving into `CarrierUI`; until then this is the person's messages and the agent's text as plain rows,
/// the preparation of the session where it stands, and a line that says the rest is coming. It reads the model's rows and nothing the person types, so a key never draws it again.
struct ChatFeedPlaceholder: View {
    let model: ConversationModel
    let retry: () -> Void
    let cancel: () -> Void
    /// The newest rows drawn: a placeholder is not a place to lay out a long session.
    private static let shown = 60

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.s12) {
                if model.loaded {
                    loaded
                } else if model.failure == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, Tokens.Space.s40).accessibilityLabel(Copy.phoneChatReading())
                }
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s12)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private var loaded: some View {
        let rows = Array(model.rows.suffix(Self.shown))
        let places = model.groups.map { (group: $0, place: preparationGroupPlace(of: $0, in: model.rows)) }
        ForEach(places.filter { $0.place == .top }, id: \.group.id) { group($0.group) }
        ForEach(rows) { row in
            line(row)
            ForEach(places.filter { $0.place == .after(row.id) }, id: \.group.id) { group($0.group) }
        }
        if model.busy, model.preparing == false {
            HStack(spacing: Tokens.Space.s8) {
                SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabel)
                Text(Copy.phoneChatWorking()).scaledFont(14).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
        Text(Copy.phoneChatFeedSoon()).scaledFont(13).foregroundStyle(.tertiary).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, Tokens.Space.s8)
    }

    private func group(_ group: PreparationGroup) -> some View {
        ChatPreparationView(
            group: group, failed: group.live && preparationFailed(group.steps, preparation: model.preparation), refusal: group.live ? model.preparationRefusal : nil, retry: retry, cancel: cancel)
    }

    @ViewBuilder private func line(_ row: FeedRow) -> some View {
        switch row {
        case .user(_, let text):
            Text(text).scaledFont(16).padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color(.secondarySystemBackground)))
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, Tokens.Space.s40)
        case .agent(_, let text, false):
            Text(text).scaledFont(16).frame(maxWidth: .infinity, alignment: .leading)
        case .decided(_, let text, let allow):
            ApprovalDecidedView(text: text, allow: allow).frame(maxWidth: .infinity, alignment: .leading)
        case .error(_, let text):
            Text(text).scaledFont(14).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
        default:
            EmptyView()
        }
    }
}
