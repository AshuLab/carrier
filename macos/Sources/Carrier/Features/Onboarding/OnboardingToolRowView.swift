import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// One tool of step 3: its icon, its name and what is known of it, and its state at the right. A tool that is missing, too old or not signed in has under its words the command that fixes it
/// in a field, with Copy and Open in Terminal; Node.js has also its download page first.
struct OnboardingToolRowView: View {
    var id: String?
    let row: OnboardingToolRow
    let first: Bool
    @Environment(\.settingsForm) private var form

    private var detail: String { onboardingToolDetail(row) }

    var body: some View {
        // the state is on the first line and the command under both, so the field has the room of the whole row
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            icon
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                HStack(spacing: Tokens.Space.s8) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                        Text(onboardingToolTitle(row.id)).fontWeight(.medium)
                        if detail.isEmpty == false {
                            Text(detail).scaledFont(11).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
                        }
                    }
                    Spacer(minLength: Tokens.Space.s8)
                    state
                }
                .frame(minHeight: onboardingTileSide)
                if let command = row.command {
                    OnboardingCommandLine(
                        name: onboardingToolTitle(row.id), command: command, link: onboardingToolLink(row.id, row.status),
                        openInTerminal: { _ = try onboardingInTerminal(row.id, row.status, opener: WorkspaceTerminalOpener()) })
                }
            }
        }
        .padding(.vertical, form ? Tokens.Space.none : Tokens.Space.s10)
        .frame(minHeight: form ? 36 : 46)
        .overlay(alignment: .top) { if form == false, first == false { SettingsDivider() } }
        .settingsAnchored(id)
    }

    @ViewBuilder private var icon: some View {
        switch row.id.icon {
        case .provider(let name): OnboardingTile { ProviderMark(name: name, size: 17) }
        case .file(let path): OnboardingTile(filled: false) { FileIconView(path: path, size: 26) }
        case .text(let text): OnboardingTile { Text(text).scaledFont(12, weight: .bold, design: .monospaced) }
        }
    }

    @ViewBuilder private var state: some View {
        if let word = onboardingToolStateWord(row.status) {
            StatusChip(text: word, tint: tint).lineLimit(1).fixedSize()
        } else {
            ProgressView().controlSize(.small).accessibilityLabel(Copy.pieceChecking())
        }
    }

    private var tint: Color {
        switch row.status {
        case .ready: .green
        case .notSignedIn, .tooOld, .serverUnavailable: .orange
        case .missing, .checking: .secondary
        }
    }
}

/// The command in a field with the two ways to run it: the clipboard, and Terminal, which runs it where the person sees it and can type a password. Fleet's setup shows `gh auth login` the same way.
struct OnboardingCommandLine: View {
    /// The tool the command is for, named by the buttons' accessibility labels.
    let name: String
    let command: String
    /// The page that installs the tool, opened by a button before the field.
    var link: URL?
    let openInTerminal: () throws -> Void
    @State private var copied = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            HStack(spacing: Tokens.Space.s6) {
                if let link {
                    Button { NSWorkspace.shared.open(link) } label: { Label(Copy.onboardingNodeDownload(), icon: .externalLink) }
                        .accessibilityLabel("\(Copy.onboardingNodeDownload()), \(name)")
                }
                Text(command).scaledFont(11.5, design: .monospaced).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    .padding(.horizontal, Tokens.Space.s8).frame(height: CarrierButtonStyle.Size.small.height)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(Color.primary.opacity(0.07)))
                    .tooltip(command)
                Button(action: copy) {
                    // both faces in one cell, so the button keeps its size while it says Copied
                    ZStack {
                        Label(Copy.onboardingCopy(), icon: .copy).opacity(copied ? 0 : 1)
                        Label(Copy.pieceCopied(), icon: .check).opacity(copied ? 1 : 0)
                    }
                }
                .accessibilityLabel("\(Copy.onboardingCopy()), \(name)")
                Button(action: runInTerminal) { Label(Copy.onboardingOpenInTerminal(), icon: .terminal) }
                    .accessibilityLabel("\(Copy.onboardingOpenInTerminal()), \(name)")
            }
            if let failure { ProblemLine(text: failure) }
        }
    }

    private func copy() {
        SystemClipboard().copy(command)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    private func runInTerminal() {
        do {
            try openInTerminal()
            failure = nil
        } catch {
            NSLog("Carrier: onboarding command in Terminal failed: %@", String(describing: error))
            failure = Copy.onboardingTerminalFailed()
        }
    }
}
