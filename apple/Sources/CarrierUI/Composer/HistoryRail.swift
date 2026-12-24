import CarrierCore
import SwiftUI

public struct HistoryRail: View {
    @Environment(\.pieceTheme) private var theme
    let back: Int
    let count: Int
    var nudges = 0
    var wordFits = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var labelShown = true
    @State private var nudge: CGFloat = 0

    public static let width: CGFloat = 18
    public static let roomForWord: CGFloat = 100
    private let pitch: CGFloat = 8
    private let height: CGFloat = 76
    private let fade: CGFloat = 16
    private let reach = 12

    public init(back: Int, count: Int, nudges: Int = 0, wordFits: Bool = true) {
        self.back = back
        self.count = count
        self.nudges = nudges
        self.wordFits = wordFits
    }

    private func tickWidth(at distance: Int) -> CGFloat {
        7 + (Self.width - 7) * exp(-Double(distance * distance) / 5)
    }

    public var body: some View {
        let at = count - 1 - back
        let content = CGFloat(count) * pitch + 2 * fade
        let centre = fade + (CGFloat(at) + 0.5) * pitch
        let offset = content <= height ? -(height - content) / 2 : min(max(centre - height / 2, 0), content - height)
        let label = back == 0 ? Copy.chatRecallLatest() : Copy.chatRecallBack(count: back)
        ZStack(alignment: .topLeading) {
            ForEach(max(0, at - reach)...min(count - 1, at + reach), id: \.self) { index in
                let active = index == at
                let size = tickWidth(at: index - at)
                Capsule()
                    .fill(active ? theme.accent : Color.primary.opacity(0.28))
                    .frame(width: size, height: 2.5)
                    .position(x: Self.width - size / 2, y: fade + (CGFloat(index) + 0.5) * pitch - offset)
            }
        }
        .frame(width: Self.width, height: height, alignment: .topLeading)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade / height), .init(color: .black, location: 1 - fade / height), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .topLeading) {
            Text(label)
                .scaledFont(11, weight: .medium).monospacedDigit().foregroundStyle(theme.accent).fixedSize()
                .opacity(labelShown && wordFits ? 1 : 0)
                .alignmentGuide(.leading) { $0.width + 10 }
                .alignmentGuide(.top) { $0.height / 2 - (centre - offset) }
        }
        .offset(y: nudge)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: at)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: labelShown)
        .task(id: back) {
            labelShown = true
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            labelShown = false
        }
        .task(id: nudges) {
            guard nudges > 0, reduceMotion == false else { return }
            withAnimation(.easeOut(duration: 0.07)) { nudge = -3 }
            try? await Task.sleep(for: .milliseconds(70))
            withAnimation(.spring(duration: 0.2, bounce: 0.4)) { nudge = 0 }
        }
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}

public struct HistoryRailNote: View {
    @State private var shown = true

    public init() {}

    public var body: some View {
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
