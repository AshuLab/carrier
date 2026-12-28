import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The app's icon, the way About draws it.
struct OnboardingIcon: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// A step's title and the line under it; `tip` is a longer word behind an ⓘ at the line's end (Fleet's setup).
struct OnboardingHeading: View {
    let title: String
    let lead: String
    var large = false
    var tip: String?

    var body: some View {
        VStack(spacing: Tokens.Space.s6) {
            Text(title).scaledFont(large ? 24 : 21, weight: .bold).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s2) {
                Text(lead).scaledFont(13.5).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if let tip { InfoTip(text: tip) }
            }
            .frame(maxWidth: 440)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The two buttons that end every step after the first: Back, a round one, and Continue (or the step's own word), which Return presses while this is the step on screen.
struct OnboardingNav: View {
    var title = Copy.onboardingContinue()
    var blocked = false
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            IconButton(icon: .arrowLeft, name: Copy.onboardingBack(), size: .large, action: back)
                .background(Circle().fill(Color.primary.opacity(0.07)))
            OnboardingMainButton(title: title, icon: .arrowRight, action: next).disabled(blocked)
        }
    }
}

/// The one accent button of a step. Return presses it while its step is the one on screen.
struct OnboardingMainButton: View {
    let title: String
    var icon: AppIcon?
    /// A fixed width, for a button whose word changes (Continue, Finish setup) and must not move what is beside it.
    var width: CGFloat?
    let action: () -> Void
    @Environment(\.onboardingActive) private var active

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s6) {
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
                if let icon { Glyph(icon, size: 12, bold: true) }
            }
            // the capsule is `width` whatever the word: the label is wider than the style's padding leaves it, and a longer word shrinks a little before it is cut
            .frame(width: width.map { $0 - Tokens.Space.s14 * 2 })
            .padding(.horizontal, width == nil ? Tokens.Space.none : -Tokens.Space.s10)
        }
        .buttonStyle(CarrierButtonStyle(.primary, size: .large))
        .keyboardShortcut(active ? .defaultAction : nil)
    }
}

/// The side of the tile at the start of a row.
let onboardingTileSide: CGFloat = AvatarSize.md.points

/// The tile for the icon at the start of a row.
struct OnboardingTile<Content: View>: View {
    var filled = true
    @ViewBuilder let content: Content

    var body: some View {
        Avatar(size: .md, fill: filled ? .neutral : .clear) { _ in content }
            .accessibilityHidden(true)
    }
}
