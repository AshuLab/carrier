import CarrierCore
import CarrierUI
import AppKit
import SwiftUI

/// Where the person is in the messages they sent, while they walk back through them with Up and Down: a short column of ticks beside the message box,
/// one per message, oldest at the top, on the side where the text starts, with the shown one in the theme's colour and a word to its left that says how far back it is and fades out when
/// the walk rests. Like the conversation's timeline, what does not fit scrolls inside the column, which fades out at both ends so it never grows,
/// and keeps the shown tick in the middle until the first or the last message is reached.
struct PromptRecallRail: View {
    @Environment(\.pieceTheme) private var theme
    /// How many steps back from the newest message the shown one is (0 for the newest), and how many messages the walk visits.
    let back: Int
    let count: Int
    /// Counts the Ups that found no older message: the column gives a small nudge up.
    var nudges = 0
    /// Whether the word has room at the left of the box: with none it is left out, and the column alone says where the walk is.
    var wordFits = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var labelShown = true
    @State private var nudge: CGFloat = 0

    static let width: CGFloat = 18
    /// The room the word needs at the left of the box: the column, the gap and the longest word.
    static let roomForWord: CGFloat = 100
    private let pitch: CGFloat = 8
    private let height: CGFloat = 76
    /// The room at each end that the fade covers: the first and the last tick are never under it.
    private let fade: CGFloat = 16
    /// The ticks drawn around the shown one, more than the column shows.
    private let reach = 12

    /// The width of a tick, as in the conversation's timeline: the shown one is the longest and its neighbours follow a bell curve around it, here
    /// around the message the walk is at and not around the pointer.
    private func tickWidth(at distance: Int) -> CGFloat {
        7 + (Self.width - 7) * exp(-Double(distance * distance) / 5)
    }

    var body: some View {
        let at = count - 1 - back
        let content = CGFloat(count) * pitch + 2 * fade
        let centre = fade + (CGFloat(at) + 0.5) * pitch
        // few messages sit in the middle of the column; many scroll, held at the ends like scrollTo(anchor: .center)
        let offset = content <= height ? -(height - content) / 2 : min(max(centre - height / 2, 0), content - height)
        let label = back == 0 ? Copy.chatRecallLatest() : Copy.chatRecallBack(count: back)
        ZStack(alignment: .topLeading) {
            ForEach(max(0, at - reach)...min(count - 1, at + reach), id: \.self) { index in
                let active = index == at
                let size = tickWidth(at: index - at)
                Capsule()
                    .fill(active ? theme.accent : Color.primary.opacity(0.28))
                    .frame(width: size, height: 2.5)
                    // the ticks hang from the side of the box, so the shown one reaches out the furthest
                    .position(x: Self.width - size / 2, y: fade + (CGFloat(index) + 0.5) * pitch - offset)
            }
        }
        .frame(width: Self.width, height: height, alignment: .topLeading)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade / height), .init(color: .black, location: 1 - fade / height), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        // the word is an overlay, so that it takes no room: the column keeps its own width, and the word hangs to its left, outside the mask
        .overlay(alignment: .topLeading) {
            Text(label)
                .scaledFont(11, weight: .medium).monospacedDigit().foregroundStyle(theme.accent).fixedSize()
                .opacity(labelShown && wordFits ? 1 : 0)
                .alignmentGuide(.leading) { $0.width + 10 }
                .alignmentGuide(.top) { $0.height / 2 - (centre - offset) }
        }
        .offset(y: nudge)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: at)
        .animation(.easeOut(duration: 0.25), value: labelShown)
        .task(id: back) {
            // the word shows at each step and goes after a moment of rest, so only the column stays
            labelShown = true
            try? await Task.sleep(for: .seconds(1.5))
            labelShown = false
        }
        .task(id: nudges) {
            guard nudges > 0, reduceMotion == false else { return }
            withAnimation(.easeOut(duration: 0.07)) { nudge = -3 }
            try? await Task.sleep(for: .milliseconds(70))
            withAnimation(.spring(duration: 0.2, bounce: 0.4)) { nudge = 0 }
        }
        // what a screen reader says at each step: how far back it is (the box itself reads the message)
        .onChange(of: back) {
            guard NSWorkspace.shared.isVoiceOverEnabled else { return }
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: label, .priority: NSAccessibilityPriorityLevel.low.rawValue])
        }
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}

/// What the box says when Up finds that no message starts as the text does: a quiet line at the left of the box that goes after a moment.
struct PromptRecallNote: View {
    @State private var shown = true

    var body: some View {
        Text(Copy.chatRecallNoMatch())
            .scaledFont(11).foregroundStyle(.secondary).fixedSize()
            .alignmentGuide(.leading) { $0.width }
            .opacity(shown ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: shown)
            .task {
                try? await Task.sleep(for: .seconds(1.6))
                shown = false
            }
            .allowsHitTesting(false)
            .accessibilityLabel(Copy.chatRecallNoMatch())
    }
}

/// The pane that holds a message box, named so the box can tell how much room it has at its left.
enum PromptPane {
    static let space = "promptPane"
}

extension View {
    /// Names the pane the message box is in; the box measures its left room in it.
    func promptPane() -> some View { coordinateSpace(.named(PromptPane.space)) }
}
