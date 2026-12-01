import CarrierCore
import CarrierUI
import SwiftUI

/// The green `:3000` pill of a port the terminal serves (`:3000 +1` for more): a click opens `http://localhost:3000` and is not the row's click.
struct TerminalPortPill: View {
    let ports: [Int]
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let first = ports.first {
            let tint = Color(Tokens.Status.done)
            Button {
                if let url = URL(string: "http://localhost:\(first)") { openURL(url) }
            } label: {
                Text(ports.count > 1 ? ":\(first) +\(ports.count - 1)" : ":\(first)")
                    .sidebarFont(.detail, weight: .semibold).monospacedDigit()
                    .foregroundStyle(tint)
                    .padding(.horizontal, Tokens.Space.s6)
                    .background(Capsule().fill(tint.opacity(0.16)))
                    .fixedSize()
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help([Copy.terminalPortOpen(port: String(first)), ports.count > 1 ? Copy.terminalPortsListening(ports: ports.map { ":\($0)" }.joined(separator: " ")) : nil]
                .compactMap { $0 }.joined(separator: "\n"))
            .accessibilityLabel(Copy.terminalPortOpen(port: String(first)))
        }
    }
}

/// The purple pill with the host a shell is on: with the purple outline of the icon, a shell on another machine is never taken for a local one.
struct TerminalRemotePill: View {
    let host: String

    var body: some View {
        let tint = Color(Tokens.ToolCall.subagents)
        HStack(spacing: Tokens.Space.s2) {
            Glyph(.lock, size: 9)
            Text(host).lineLimit(1).truncationMode(.middle)
        }
        .sidebarFont(.detail, weight: .semibold)
        .foregroundStyle(tint)
        .padding(.horizontal, Tokens.Space.s6)
        .background(Capsule().fill(tint.opacity(0.16)))
        .frame(maxWidth: 130, alignment: .leading)
        .help(Copy.terminalRemoteShell(host: host))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.terminalRemoteShell(host: host))
    }
}
