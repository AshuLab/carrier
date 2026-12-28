import CarrierCore
import CarrierUI
import SwiftUI

// The small parts Fleet's setup steps are made of (docs/ui.md, "Fleet's setup"): the frame of a step, the footer under it and the choice card. The rest is the first-run flow's (`OnboardingParts`).

/// One step: its icon, its title and the line under it (with an ⓘ for the longer word), what the step asks, and the footer under it. The blocks rise one after the other, as in the first-run flow.
struct FleetStepFrame<Content: View>: View {
    let icon: AppIcon
    let title: String
    let lead: String
    var tip: String?
    let nav: FleetNav
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            Glyph(icon, size: 30).foregroundStyle(.primary).accessibilityHidden(true).onboardingRise(0)
            OnboardingHeading(title: title, lead: lead, tip: tip).padding(.top, Tokens.Space.s10).onboardingRise(1)
            content.padding(.top, Tokens.Space.s16).onboardingRise(2)
            nav.padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
        .buttonStyle(CarrierButtonStyle())
    }
}

/// Back, Continue (Finish setup takes its place, at the same width) and "Step n of N" under them. Back is a round button that leaves its room when there is nothing to go back to, so the main button
/// stays where it is; the ⓘ of Finish is on the other side for the same reason.
struct FleetNav: View {
    let flow: FleetSetupFlow
    let canContinue: Bool
    var finishing = false
    let back: () -> Void
    let next: () -> Void
    let finish: () -> Void

    private static let side: CGFloat = 40

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s6) {
                Group {
                    if flow.isFirst == false {
                        IconButton(icon: .arrowLeft, name: Copy.fleetSetupBack(), size: .large, action: back).background(Circle().fill(Color.primary.opacity(0.07)))
                    }
                }
                .frame(width: Self.side, alignment: .trailing)
                OnboardingMainButton(title: flow.isLast ? Copy.fleetSetupFinish() : Copy.fleetSetupContinue(), width: 132, action: flow.isLast ? finish : next)
                    .disabled(canContinue == false || finishing)
                Group {
                    if flow.isLast { InfoTip(text: Copy.fleetTipFinish()) }
                }
                .frame(width: Self.side, alignment: .leading)
            }
            Text(flow.positionText()).scaledFont(11.5).foregroundStyle(.tertiary)
        }
    }
}

/// "Skip the rest", at the bottom right of the page from the second step until the last: it saves what was chosen and the defaults. Quiet, so that Continue stays the one main button.
struct FleetSkip: View {
    let enabled: Bool
    let skip: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s2) {
            Button(action: skip) { Text(Copy.fleetSetupSkip()).scaledFont(11.5) }
                .buttonStyle(CarrierButtonStyle(.ghost)).disabled(enabled == false)
            InfoTip(text: Copy.fleetTipSkip())
        }
        .padding(.trailing, Tokens.Space.s12).padding(.bottom, Tokens.Space.s10)
    }
}

/// A choice of a setup (Fleet's first step, the access of the first run): a radio mark, a title with a badge when there is one and a line, in a card that has the accent's edge while chosen.
struct FleetChoiceCard<Extra: View>: View {
    let title: String
    let detail: String
    var badge: String?
    var minHeight: CGFloat = 76
    let selected: Bool
    let choose: () -> Void
    @ViewBuilder var extra: Extra
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        Button(action: choose) {
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                Glyph(selected ? .radioOn : .circle, size: 16).foregroundStyle(selected ? theme.accent : .secondary).padding(.top, Tokens.Space.s1).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(title).scaledFont(13, weight: .semibold)
                        if let badge { Badge(badge, tone: .success) }
                    }
                    Text(detail).scaledFont(11.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    extra
                }
                Spacer(minLength: Tokens.Space.none)
            }
            .padding(Tokens.Space.s14)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color.primary.opacity(selected ? 0.1 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(selected ? theme.accent : Color.clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

extension FleetChoiceCard where Extra == EmptyView {
    init(title: String, detail: String, badge: String? = nil, minHeight: CGFloat = 76, selected: Bool, choose: @escaping () -> Void) {
        self.init(title: title, detail: detail, badge: badge, minHeight: minHeight, selected: selected, choose: choose) { EmptyView() }
    }
}

/// A sentence under a group, with the ⓘ for its reason and a link at the end when there is one to follow.
struct FleetCaption: View {
    let text: String
    var tip: String?
    var link: (title: String, run: () -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s4) {
            Text(text).scaledFont(11.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let tip { InfoTip(text: tip) }
            Spacer(minLength: Tokens.Space.s8)
            if let link { Button(action: link.run) { Text(link.title).scaledFont(11.5) }.buttonStyle(CarrierButtonStyle(.ghost)) }
        }
        .padding(.horizontal, Tokens.Space.s14).padding(.top, Tokens.Space.s6)
    }
}
