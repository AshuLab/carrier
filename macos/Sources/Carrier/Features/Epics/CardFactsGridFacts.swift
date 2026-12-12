import CarrierCore
import CarrierUI
import SwiftUI

extension CardFactsGrid.Fact {
    /// The line of a card's facts as the grid draws it; an agent's is its account's mark and short name, as the store has them for `host`, the host the card's session or epic is on.
    @MainActor init(_ fact: CardFact, host: String) {
        let kind: Kind =
            switch fact.kind {
            case .text: .text
            case .path: .path
            case .branch: .branch
            case .agent:
                .account(mark: AccountMark(account: fact.value, host: host, size: 12), name: ProviderIdentityStore.shared.shortName(of: fact.value, host: host))
            }
        self.init(label: fact.label, value: fact.value, kind: kind, detail: fact.detail)
    }
}

extension CardFactsGrid {
    @MainActor init(facts: [CardFact], host: String, @ViewBuilder extra: @escaping () -> Extra) { self.init(facts: facts.map { Fact($0, host: host) }, extra: extra) }
}

extension CardFactsGrid where Extra == EmptyView {
    @MainActor init(facts: [CardFact], host: String) { self.init(facts: facts.map { Fact($0, host: host) }) }
}
