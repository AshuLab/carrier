import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A line of the agents step: a tile, a name with a word under it, what goes at its right and what goes under both.
struct OnboardingAgentLine<Icon: View, Trailing: View, Below: View>: View {
    let title: String
    let detail: String
    let first: Bool
    @ViewBuilder let icon: Icon
    @ViewBuilder let trailing: Trailing
    @ViewBuilder var below: Below

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            OnboardingTile { icon }
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                HStack(spacing: Tokens.Space.s8) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                        Text(title).fontWeight(.medium)
                        if detail.isEmpty == false { Text(detail).scaledFont(11).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                    }
                    Spacer(minLength: Tokens.Space.s8)
                    trailing
                }
                .frame(minHeight: onboardingTileSide)
                below
            }
        }
        .padding(.vertical, Tokens.Space.s8)
        .overlay(alignment: .top) { if first == false { SettingsDivider() } }
    }
}

extension OnboardingAgentLine where Below == EmptyView {
    init(title: String, detail: String, first: Bool, @ViewBuilder icon: () -> Icon, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, detail: detail, first: first, icon: icon, trailing: trailing) { EmptyView() }
    }
}

/// An agent a session can start with; the whole line chooses it.
struct OnboardingAgentChoice: View {
    let tool: ProviderTool
    let selected: Bool
    let first: Bool
    let choose: () -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        Button(action: choose) {
            OnboardingAgentLine(title: tool.title, detail: tool.version ?? "", first: first) {
                ProviderMark(name: tool.icon, size: 17)
            } trailing: {
                Glyph(selected ? .radioOn : .circle, size: 16).foregroundStyle(selected ? theme.accent : .secondary).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// An agent that is here and not signed in, with the line that does it.
struct OnboardingSignInRow: View {
    let tool: ProviderTool
    let first: Bool

    var body: some View {
        OnboardingAgentLine(title: tool.title, detail: tool.version ?? "", first: first) {
            ProviderMark(name: tool.icon, size: 17)
        } trailing: {
            EmptyView()
        } below: {
            if let line = tool.signInLine {
                OnboardingCommandLine(name: tool.title, command: line, openInTerminal: {
                    let account = tool.signedOutAccount
                    _ = try providerInTerminal(.signIn, harness: tool.id, command: account?.command, configDir: account?.configDir, opener: fleetTerminalOpener())
                })
            }
        }
    }
}

/// An agent that is not here: its maker's line to copy and its page, once the person asks. Carrier never runs it.
struct OnboardingInstallRow: View {
    let tool: ProviderTool
    let first: Bool
    @State private var isOpen = false

    var body: some View {
        OnboardingAgentLine(title: tool.title, detail: "", first: first) {
            ProviderMark(name: tool.icon, size: 17)
        } trailing: {
            if isOpen == false { Button(Copy.providersInstallTitle()) { isOpen = true }.accessibilityLabel("\(Copy.providersInstallTitle()), \(tool.title)") }
        } below: {
            if isOpen, let install = agentInstall(tool.id) {
                if let command = install.command { OnboardingCommandLine(name: tool.title, command: command) }
                Button { NSWorkspace.shared.open(install.page) } label: { Label(install.page.host() ?? Copy.providersInstallPage(), icon: .externalLink) }
                    .buttonStyle(CarrierButtonStyle(.ghost)).accessibilityLabel("\(Copy.providersInstallPage()), \(tool.title)")
            }
        }
    }
}
