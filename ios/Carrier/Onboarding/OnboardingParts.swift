import CarrierCore
import CarrierUI
import SwiftUI

/// The app's icon as the welcome and the last step draw it: the mark, white, on a dark tile; with `badge`, the green check at its corner.
struct OnboardingIcon: View {
    let side: CGFloat
    var badge = false

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.235, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.23), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: side, height: side)
            .overlay { BrandMark().foregroundStyle(.white).padding(side * 0.2) }
            .overlay(RoundedRectangle(cornerRadius: side * 0.235, style: .continuous).strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.25), radius: side * 0.12, y: side * 0.08)
            .overlay(alignment: .bottomTrailing) {
                if badge {
                    Circle().fill(Color.green).frame(width: side * 0.44, height: side * 0.44)
                        .overlay { Glyph(.check, size: side * 0.24, bold: true).foregroundStyle(.white) }
                        .background(Circle().fill(Color(.systemBackground)).padding(-3))
                        .offset(x: side * 0.12, y: side * 0.08)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A step's title and the line under it.
struct OnboardingHeading: View {
    let title: String
    let lead: String
    var large = false

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            Text(title).scaledFont(large ? 30 : 25, weight: .bold).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(lead).scaledFont(16).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}

/// The tile at the start of a row: a glyph on a soft square.
struct OnboardingTile<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: 38, height: 38)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.08)))
            .accessibilityHidden(true)
    }
}

/// A command the person runs elsewhere, in the code font, with a Copy button at its end.
struct CommandChip: View {
    let command: String
    @State private var copied = false

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(command).codeFont(12.5).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            Button {
                UIPasteboard.general.string = command
                copied = true
            } label: {
                Glyph(copied ? .check : .copy, size: 14).frame(width: 34, height: 30)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.roundedRectangle(radius: 9))
            .accessibilityLabel(copied ? Copy.phoneCommandCopied() : Copy.onboardingCopy())
            .sensoryFeedback(.success, trigger: copied)
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(2))
                copied = false
            }
        }
        .padding(.leading, Tokens.Space.s12).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
}

/// The bar at the bottom of a step: Back (a round glass button, none on the first step) and the one main button, over the dots that say where the person is.
struct OnboardingBar: View {
    let position: Int
    let count: Int
    var back: (() -> Void)?
    let title: String
    var icon: AppIcon?
    var busy = false
    var enabled = true
    let next: () -> Void

    var body: some View {
        VStack(spacing: Tokens.Space.s16) {
            HStack(spacing: Tokens.Space.s12) {
                if let back {
                    Button(action: back) { Glyph(.arrowLeft, size: 18, bold: true).frame(width: 30, height: 30) }
                        .buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
                        .accessibilityLabel(Copy.onboardingBack())
                }
                Button(action: next) {
                    HStack(spacing: Tokens.Space.s8) {
                        if busy { ProgressView().controlSize(.small) }
                        Text(title).scaledFont(17, weight: .semibold).lineLimit(1).minimumScaleFactor(0.8)
                        if icon != nil, busy == false, let icon { Glyph(icon, size: 14, bold: true) }
                    }
                    .frame(maxWidth: back == nil ? 280 : .infinity, minHeight: 30)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
                .disabled(enabled == false || busy)
            }
            .frame(maxWidth: 420)
            OnboardingDots(position: position, count: count)
        }
        .padding(.horizontal, Tokens.Space.s24).padding(.top, Tokens.Space.s16).padding(.bottom, Tokens.Space.s12)
        .frame(maxWidth: .infinity)
        // what scrolls under the bar fades out instead of showing through between the buttons
        .background(LinearGradient(stops: [.init(color: Color(.systemBackground).opacity(0), location: 0), .init(color: Color(.systemBackground), location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
}

/// Where the person is, as dots: the current one is longer and in the accent. VoiceOver reads the position as words.
private struct OnboardingDots: View {
    let position: Int
    let count: Int
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            ForEach(1...count, id: \.self) { index in
                Capsule().fill(index == position ? theme.accent : Color.primary.opacity(0.18)).frame(width: index == position ? 18 : 6, height: 6)
            }
        }
        .animation(.smooth(duration: 0.25), value: position)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.onboardingStepPosition(step: position, total: count))
    }
}

/// A state the step is in that is not the happy one: a tile with its glyph, a title, a line, and what the state needs under it (a field, a command).
struct OnboardingProblem<Extra: View>: View {
    let icon: AppIcon
    var tint: Color = .orange
    let title: String
    let line: String
    @ViewBuilder let extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                OnboardingTile { Glyph(icon, size: 18).foregroundStyle(tint) }
                VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                    Text(title).scaledFont(16, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text(line).scaledFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            extra
        }
        .padding(Tokens.Space.s14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))
        .accessibilityElement(children: .contain)
    }
}
