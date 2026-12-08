import CarrierCore
import CarrierUI
import SwiftUI

/// Where the session changed agent, in the feed: a fine line across, and on it a glass capsule with the agent it was and the one it is, each with its mark, its
/// name and the model it runs, as the person set them up in `providers.json` (the account's icon, color and label); under it, quieter, what the new one has of the
/// conversation (`handoffDetail`). It splits the conversation at the exact message the change came with.
struct AgentSwitchDivider: View {
    let switched: ChatEvent.Switched
    /// The host that owns the session: the accounts the two agents ran on are its (docs/adr/server/0079).
    let host: String
    /// The host is still changing the agent: a spinner stands where the arrow will be, and what carried over is not said yet. When it ends the row is this
    /// same one (it keeps its id), so the spinner gives way to the arrow, the new agent's model fills in and the line appears, all in one easing.
    var working = false
    private let store = ProviderIdentityStore.shared
    /// A divider that is born working comes in: the capsule is born at the middle of the line and settles, and then the two lines grow out from it to the sides.
    /// One that is already recorded (the history of a session) is simply there.
    @State private var capsuleIn: Bool
    @State private var linesIn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(switched: ChatEvent.Switched, host: String, working: Bool = false) {
        self.switched = switched
        self.host = host
        self.working = working
        _capsuleIn = State(initialValue: working == false)
        _linesIn = State(initialValue: working == false)
    }

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s12) {
                line(grows: .trailing)
                HStack(spacing: Tokens.Space.s10) {
                    side(switched.from, model: switched.fromModel)
                    ZStack {
                        Glyph(.arrowRight, size: 10, bold: true).foregroundStyle(.secondary).opacity(working ? 0 : 1).scaleEffect(working ? 0.6 : 1)
                        if working { SpinningRing(diameter: 11, lineWidth: 1.6, color: .secondaryLabelColor).transition(.opacity.combined(with: .scale(scale: 0.6))) }
                    }
                    .frame(width: 12, height: 12).accessibilityHidden(true)
                    side(switched.to, model: switched.toModel)
                }
                .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s6)
                .glassSurface(.regular, flat: Color.primary.opacity(0.07), in: Capsule())
                .scaleEffect(capsuleIn ? 1 : 0.35).opacity(capsuleIn ? 1 : 0)
                line(grows: .leading)
            }
            if working == false {
                Text(handoffDetail(to: store.shortName(of: switched.to, host: host))).scaledFont(11.5).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.horizontal, Tokens.Space.s24)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, Tokens.Space.s6)
        .animation(.smooth(duration: 0.35), value: working)
        .onAppear {
            guard capsuleIn == false else { return }
            if reduceMotion {
                capsuleIn = true
                linesIn = true
                return
            }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { capsuleIn = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.3)) { linesIn = true }
        }
        .animation(.smooth(duration: 0.35), value: switched.toModel)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(working ? Copy.chatSwitchWorking(from: spoken(switched.from, switched.fromModel), to: spoken(switched.to, switched.toModel)) : Copy.chatSwitchSpoken(from: spoken(switched.from, switched.fromModel), to: spoken(switched.to, switched.toModel), detail: handoffDetail(to: store.shortName(of: switched.to, host: host))))
    }

    /// A fine line that grows from the capsule outward: it is anchored at the capsule's side and stretches to the edge.
    private func line(grows anchor: UnitPoint) -> some View {
        Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1).scaleEffect(x: linesIn ? 1 : 0, y: 1, anchor: anchor).opacity(linesIn ? 1 : 0)
    }

    /// An agent as its account says it: the mark in its color, its label in the same color, and the model beside it, quiet.
    private func side(_ agent: String, model: String?) -> some View {
        let color = store.identity(of: agent, host: host).color?.color
        return HStack(spacing: Tokens.Space.s6) {
            AccountMark(account: agent, host: host, size: 13).accessibilityHidden(true)
            Text(store.shortName(of: agent, host: host)).scaledFont(12, weight: .semibold).foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary)).lineLimit(1)
            if let name = modelName(model) { Text(name).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1) }
        }
    }

    private func modelName(_ model: String?) -> String? { TurnSummary(model: model).shortModel }

    private func spoken(_ agent: String, _ model: String?) -> String { [store.shortName(of: agent, host: host), modelName(model)].compactMap { $0 }.joined(separator: ", ") }
}
