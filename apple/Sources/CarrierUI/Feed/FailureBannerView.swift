import CarrierCore
import SwiftUI

/// A `FailureBanner` as an alert: an error when the turn failed, a warning when the provider is not signed in (chat-ui-conv.html, section 3).
public struct FailureBannerView: View {
    let banner: FailureBanner
    /// The agent that failed or was refused: when its account has an icon, a color or a label, its mark stands before the title.
    var agent: String?
    /// The host whose account `agent` is: the host that owns the session (docs/adr/server/0079), or the draft's host for a view that has no session.
    let host: String
    /// Copy details puts the provider's text on the pasteboard; a failed turn has it, a refusal says its reason in full already.
    let copyDetails: Bool
    let retry: (() -> Void)?

    public init(banner: FailureBanner, agent: String? = nil, host: String, copyDetails: Bool, retry: (() -> Void)?) {
        self.banner = banner
        self.agent = agent
        self.host = host
        self.copyDetails = copyDetails
        self.retry = retry
    }

    /// An account with none of the three shows the title alone, as it always did.
    private var markedAccount: String? {
        guard let agent, ProviderIdentityStore.shared.identity(of: agent, host: host) != .none else { return nil }
        return agent
    }

    public var body: some View {
        AlertView(
            banner.warns ? .warning : .error, title: banner.title, line: banner.detail,
            action: retry.map { (Copy.pieceTryAgain(), $0) }, actionIcon: .refresh
        )
        .hint(banner.hint)
        .copyDetails(copyDetails ? copy : nil)
        .media { if let markedAccount { AccountMark(account: markedAccount, host: host, size: 13) } }
    }

    private func copy() {
        copyToPasteboard(banner.detail)
    }
}
