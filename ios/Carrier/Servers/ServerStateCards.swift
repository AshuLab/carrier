import CarrierCore
import CarrierUI
import SwiftUI

enum ServerUpdate {
    /// What a server on an old Carrier is told to run, here and in the onboarding.
    static let command = "brew upgrade carrier"
}

/// A server on a protocol the app does not speak, which the app does not talk to: which side to update and, for the server, the command (prototype 9.3). It shows on the server's page.
struct VersionNeededCard: View {
    let name: String
    let match: ProtocolMatch
    let info: ServerInfo?

    var body: some View {
        EmptyStateView(icon: .download, title: title, line: line, size: .compact, tint: .orange)
            .footer {
                if match == .carrierOlder {
                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        Text(Copy.phoneVersionServerCommand()).scaledFont(13).foregroundStyle(.secondary)
                        CommandChip(command: ServerUpdate.command)
                    }
                }
            }
    }

    private var title: String { match == .carrierOlder ? Copy.phoneUpdateTitle(name: name) : Copy.phoneVersionAppTitle() }

    private var line: String {
        guard let info else { return match == .carrierOlder ? Copy.phoneUpdateServerTooOld() : "" }
        let theirs = String(info.protocolVersion)
        return match == .carrierOlder
            ? Copy.phoneUpdateServerLine(version: info.version, theirs: theirs, lowest: String(lowestSupportedProtocol))
            : Copy.phoneUpdateAppLine(version: info.version, theirs: theirs, highest: String(supportedProtocol))
    }
}

/// A server that answers 401 (its token was rotated, or never given): where the token comes from, a field for it and Connect. A token the server accepts is kept in the Keychain and the connection reads again at once (prototype 9.4).
struct TokenCard: View {
    let record: ServerRecord
    @State private var token = ""
    @State private var trying = false
    @State private var said: String?
    @State private var tries = 0

    var body: some View {
        EmptyStateView(icon: .lock, title: Copy.phoneServerTokenTitle(name: record.name), line: said ?? Copy.phoneTokenDetail(), size: .compact)
            .footer {
                VStack(spacing: Tokens.Space.s12) {
                    HStack(spacing: Tokens.Space.s8) {
                        Glyph(.lock, size: 16).foregroundStyle(.tertiary)
                        SecureField(Copy.phoneTokenPlaceholder(), text: $token)
                            .codeFont(15).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go)
                            .onSubmit { Task { await connect() } }
                            .onChange(of: token) { said = nil }
                        PasteButton(payloadType: String.self) { token = $0.first ?? token }
                            .labelStyle(.iconOnly).buttonBorderShape(.capsule).controlSize(.small)
                    }
                    .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s10).frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.07)))
                    Button { Task { await connect() } } label: {
                        HStack(spacing: Tokens.Space.s8) {
                            if trying { ProgressView().controlSize(.small) }
                            Text(Copy.phoneTokenConnect()).scaledFont(17, weight: .semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || trying)
                }
                .frame(maxWidth: 360)
            }
            .sensoryFeedback(.error, trigger: tries) { _, _ in said != nil }
    }

    /// Asks the server with the token: it is kept (and the connection reads again) only when the server accepts it.
    private func connect() async {
        guard trying == false else { return }
        trying = true
        defer { trying = false }
        let result = await ServerEntry().give(token: token, to: record)
        tries += 1
        switch result {
        case .added, .updated, .differentVersion: said = nil
        case .needsToken: said = Copy.phoneTokenWrong()
        case .blocked: said = Copy.phoneServerBlocked()
        case .noAnswer: said = Copy.phoneNoAnswerDetail()
        case .unexpectedStatus(let status): said = Copy.phoneUnexpectedStatus(status: String(status))
        case .invalid: said = Copy.phoneInvalidAddress()
        case .notKept: said = Copy.phoneNotKept()
        }
    }
}
