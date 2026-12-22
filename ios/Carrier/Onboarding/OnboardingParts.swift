import CarrierCore
import CarrierUI
import SwiftUI

/// The app's icon as the lock draws it: the mark, white, on a dark tile.
struct OnboardingIcon: View {
    let side: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.235, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.23), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: side, height: side)
            .overlay { BrandMark().foregroundStyle(.white).padding(side * 0.2) }
            .overlay(RoundedRectangle(cornerRadius: side * 0.235, style: .continuous).strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.25), radius: side * 0.12, y: side * 0.08)
            .accessibilityHidden(true)
    }
}

/// A screen's title and the line under it: 28 bold and 17, 8 apart.
struct OnboardingHeading: View {
    let title: String
    let lead: String

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            Text(title).scaledFont(28, weight: .bold).accessibilityAddTraits(.isHeader)
            Text(lead).scaledFont(17).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}

extension View {
    /// The solid box of a card, a row or a field.
    func onboardingCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.primary.opacity(0.08)))
    }

    /// What a screen holds, in its column: 24 at the sides, and no wider than a phone on a bigger screen.
    func onboardingColumn() -> some View {
        padding(.horizontal, Tokens.Space.s24).frame(maxWidth: 520).frame(maxWidth: .infinity)
    }

    /// Comes up into place as its screen appears, the `order`th after `delay`; still with Reduce Motion.
    func rise(_ order: Int, after delay: Double = 0) -> some View { modifier(Rise(delay: delay + Double(order) * 0.08)) }
}

private struct Rise: ViewModifier {
    let delay: Double
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(up || reduceMotion ? 1 : 0)
            .offset(y: up || reduceMotion ? 0 : 14)
            .onAppear { withAnimation(.easeOut(duration: 0.6).delay(delay)) { up = true } }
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

/// Copy of a command the person runs elsewhere: the glyph turns into a tick for two seconds.
struct CopyButton: View {
    let command: String
    var size = CGSize(width: 44, height: 44)
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = command
            copied = true
        } label: {
            Glyph(copied ? .check : .copy, size: 18).frame(width: size.width, height: size.height).contentShape(.rect)
        }
        .accessibilityLabel(copied ? Copy.phoneCommandCopied() : Copy.onboardingCopy())
        .accessibilityValue(command)
        .sensoryFeedback(.success, trigger: copied)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

/// A command the person runs elsewhere, in the code font, with a Copy button at its end.
struct CommandChip: View {
    let command: String

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(command).codeFont(13).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            CopyButton(command: command, size: CGSize(width: 34, height: 30))
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: 9))
        }
        .padding(.leading, Tokens.Space.s12).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
}

/// The foot of every screen: the main button, always at the same height, the second action under it, and the dots that say where the person is (none without a `position`).
struct OnboardingFoot<Secondary: View>: View {
    let position: Int?
    let title: String
    var symbol: String?
    var busy = false
    var enabled = true
    let action: () -> Void
    @ViewBuilder let secondary: Secondary

    var body: some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: Tokens.Space.s8) {
                    if busy { ProgressView().controlSize(.small) } else if let symbol { Image(systemName: symbol) }
                    Text(title).lineLimit(1).minimumScaleFactor(0.8)
                }
                .scaledFont(17, weight: .semibold)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
            .disabled(enabled == false || busy)
            ZStack { secondary.scaledFont(15, weight: .semibold) }.frame(maxWidth: .infinity, minHeight: 44)
            if let position { OnboardingDots(position: position, count: 3) }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, Tokens.Space.s24).padding(.top, Tokens.Space.s16).padding(.bottom, Tokens.Space.s4)
        .frame(maxWidth: .infinity)
        // what scrolls under the foot, at large text sizes, fades out instead of showing through between the buttons
        .background(LinearGradient(stops: [.init(color: Color.themeWindow.opacity(0), location: 0), .init(color: Color.themeWindow, location: 0.15)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
}

/// A link under the main button, with a finger's height.
struct OnboardingLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text(title).frame(minHeight: 44).contentShape(.rect) }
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
                Capsule().fill(index == position ? theme.accent : Color.primary.opacity(0.2)).frame(width: index == position ? 22 : 6, height: 6)
            }
        }
        .smoothly(value: position)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.onboardingStepPosition(step: position, total: count))
    }
}

/// A state the address form is in that is not the happy one: a tile with its glyph, a title, a line, and what the state needs under it (a field, a command).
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
                    Text(title).scaledFont(15, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text(line).scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            extra
        }
        .padding(Tokens.Space.s16)
        .onboardingCard()
        .accessibilityElement(children: .contain)
    }
}

/// A state in a word or two: a dot and the words, tinted. Tailscale on the connect step, the host's name once connected.
struct OnboardingPill: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Circle().frame(width: 7, height: 7).accessibilityHidden(true)
            Text(text).scaledFont(13, weight: .semibold)
        }
        .foregroundStyle(color)
        .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
        .background(Capsule().fill(color.opacity(0.16)))
        .accessibilityElement(children: .combine)
    }
}
