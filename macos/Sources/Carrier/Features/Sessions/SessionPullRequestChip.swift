import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A session's pull request in its row: its number and how it stands, tinted by its state (`SessionPullRequest.tone`). A click opens it on GitHub.
struct SessionPullRequestChip: View {
    let pr: SessionPullRequest

    var body: some View {
        Button {
            // only a web address opens: what the host says of a pull request is not a command
            if let url = browserURL(pr.url) { NSWorkspace.shared.open(url) }
        } label: {
            Badge(pr.chipText(), tone: pr.tone.badge, icon: .gitPullRequest).contentShape(Capsule())
        }
        .buttonStyle(.plain).help(Copy.sessionPrOpenHelp(number: String(pr.number))).accessibilityLabel(pr.spoken()).accessibilityHint(Copy.sessionPrOpenHint())
    }
}

/// The lines a session changed, as plain text: "+86 −12".
struct DiffText: View {
    let diff: SessionDiff

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            Text("+\(diff.added)").foregroundStyle(Color.sessionDone)
            Text("−\(diff.removed)").foregroundStyle(Color.red)
        }
        .scaledFont(11).monospacedDigit().lineLimit(1).fixedSize()
    }
}

extension SessionPullRequest {
    /// The colour of its state: green open, red failing, the purple GitHub gives a merged one, grey for a draft or a closed one.
    var tint: Color {
        switch tone {
        case .open: Color.sessionDone
        case .failing: .red
        case .merged: Color(Tokens.PullRequest.merged)
        case .quiet: .secondary
        }
    }
}

/// The third line of a sidebar row: the pull request and the lines changed in one `.ghost` badge. The capsule is always there, so nothing moves when it
/// shows its fill: none at rest, a quiet one under the pointer, a light one on the selected row, whose fill is already deep.
/// No colour but a dot for the state (hollow for a draft or a closed one); the words and the lines are grey.
struct SessionWorkPill: View {
    let pr: SessionPullRequest?
    let diff: SessionDiff?
    @Environment(\.rowState) private var state

    var body: some View {
        if pr != nil || diff != nil {
            Badge(style: .ghost) {
                HStack(spacing: Tokens.Space.s6) {
                    if let pr {
                        Button {
                            // only a web address opens: what the host says of a pull request is not a command
                            if let url = browserURL(pr.url) { NSWorkspace.shared.open(url) }
                        } label: {
                            HStack(spacing: Tokens.Space.s5) {
                                if pr.tone == .quiet {
                                    Circle().strokeBorder(pr.tint, lineWidth: 1.3).frame(width: 6, height: 6)
                                } else {
                                    Circle().fill(pr.tint).frame(width: 6, height: 6)
                                }
                                Text(pr.chipText())
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).help(Copy.sessionPrOpenHelp(number: String(pr.number))).accessibilityLabel(pr.spoken()).accessibilityHint(Copy.sessionPrOpenHint())
                    }
                    if pr != nil, diff != nil { Rectangle().frame(width: 1, height: 9).opacity(0.3) }
                    if let diff { Text("+\(diff.added) −\(diff.removed)") }
                }
                .lineLimit(1).fixedSize()
            }
            .animation(.easeOut(duration: 0.12), value: state)
        }
    }
}

extension SessionPullRequest.Tone {
    /// The badge's tone of the state: green open, red failing, GitHub's purple merged, grey for a draft or a closed one.
    var badge: BadgeTone {
        switch self {
        case .open: .success
        case .failing: .danger
        case .merged: .merged
        case .quiet: .neutral
        }
    }
}
