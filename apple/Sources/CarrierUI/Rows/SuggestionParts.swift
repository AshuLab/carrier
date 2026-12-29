import CarrierCore
import SwiftUI

extension ChatCommand.Kind {
    public var color: Color { self == .skill ? .purple : .teal }
}

extension Suggestion {
    public var row: SuggestionRow {
        var hint: String?
        let detail: String
        var mono = false
        var disabled = false
        switch self {
        case .command(let command): (hint, detail, mono) = (command.argumentHint, command.summary, true)
        case .agent(let agent): detail = agent.harness.capitalized
        case .session(let session):
            let state: String? = switch session.state {
            case .working: Copy.chatReachWorking()
            case .waitingApproval: Copy.chatReachWaiting()
            case .preparing: Copy.chatReachPreparing()
            case .idle: nil
            }
            let ago = agoText(session.lastActiveAt, now: Int(Date().timeIntervalSince1970 * 1000))
            detail = ([state].compactMap { $0 } + [session.repository, session.shortId, ago]).joined(separator: " · ")
        case .host(let host):
            (detail, disabled) = (host.answers ? Copy.chatSuggestionsHost() : Copy.serversReachUnreachable(), host.answers == false)
        }
        return SuggestionRow(id: id, prefix: prefix, name: name, hint: hint, detail: detail, mono: mono, disabled: disabled)
    }
}

public struct SuggestionMark: View {
    private let suggestion: Suggestion
    private let host: String

    public init(_ suggestion: Suggestion, host: String) {
        (self.suggestion, self.host) = (suggestion, host)
    }

    public var body: some View {
        switch suggestion {
        case .command(let command):
            Avatar(size: .sm, fill: .soft(command.kind.color, opacity: 0.14)) { _ in Glyph(command.kind.symbol, size: 12).foregroundStyle(command.kind.color) }
        case .agent(let agent):
            Avatar(size: .sm) { AccountMark(account: agent.name, host: host, size: $0) }
        case .session(let session):
            Avatar(size: .sm, fill: .tone(.accent), badge: session.state == .idle ? nil : .dot(session.state == .waitingApproval ? Color.attention : Color.green)) { _ in
                Glyph(.message, size: 12)
            }
        case .host(let choice):
            Avatar(size: .sm, fill: .tone(.accent)) { _ in
                if let app = choice.icon.appIcon {
                    Glyph(app, size: 12)
                } else {
                    #if os(macOS)
                    Image(nsImage: BrandLogo.markImage(side: 12)).renderingMode(.template)
                    #else
                    BrandMark().frame(width: 12, height: 12)
                    #endif
                }
            }
        }
    }
}
