import CarrierCore
import CarrierUI
import SwiftUI

// The parts the two lists of the header's capsule share: the Subagents list and the Processes list each open under their own button, with a Running section over a
// Finished (or Ended) one.

/// The line over a section: "Running · 2" with the accent and a beating dot, "Finished · 3" in grey, and at its end a link (Stop all, Clear).
struct BackgroundSectionLine: View {
    let title: String
    let running: Bool
    var action: (title: String, help: String?, run: () -> Void)?
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            if running { PulsingDot() } else { Circle().fill(Color.secondary.opacity(0.5)).frame(width: 6, height: 6) }
            Text(title).scaledFont(11, weight: .semibold).textCase(.uppercase).tracking(0.4)
            Spacer(minLength: Tokens.Space.s8)
            if let action {
                Button(action.title, action: action.run)
                    .buttonStyle(.carrier(.link))
                    .help(action.help ?? "")
            }
        }
        .foregroundStyle(running ? theme.accent : Color.secondary)
        .padding(.horizontal, Tokens.Space.s10)
        .padding(.top, Tokens.Space.s8)
        .padding(.bottom, Tokens.Space.s2)
        .accessibilityElement(children: .contain)
    }
}

/// The mark of a row that ended: a check, a red warning triangle or a stop square.
struct EndedMark: View {
    enum Kind { case completed, failed, stopped }
    let kind: Kind

    var body: some View {
        switch kind {
        case .completed: Glyph(.check, size: 12, bold: true).foregroundStyle(.green)
        case .failed: Glyph(.warning, size: 12).foregroundStyle(.red)
        case .stopped: Glyph(.stopFilled, size: 8).foregroundStyle(.secondary)
        }
    }
}

/// The soft accent behind a row that runs.
struct LiveRowFill: View {
    @Environment(\.pieceTheme) private var theme

    var body: some View { RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(theme.accent.opacity(0.09)) }
}
