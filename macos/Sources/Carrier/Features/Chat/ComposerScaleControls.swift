import CarrierCore
import CarrierUI
import SwiftUI

/// The colours a gradient of a scale runs through: the colour of each step when they differ (green, orange, red), and for one colour that
/// is the same at every step, from a lighter shade of it to itself.
private func gradientColors(_ colors: [Color]) -> [Color] {
    guard let first = colors.first else { return [Color.secondary] }
    let one = colors.dropFirst().allSatisfy { $0 == first }
    return one ? [first.mix(with: .white, by: 0.5), first] : colors
}

/// A slider whose values are steps: a thin track with a dot per step, filled up to a white thumb by a gradient across the whole track, with
/// diagonal stripes running inside the fill (quicker while it is dragged, still with Reduce motion). A click or a drag picks the nearest
/// step; the choice is made when the finger lets go.
struct StepSlider: View {
    let count: Int
    let index: Int
    /// The colour of each step, from the first to the last.
    let colors: [Color]
    @Binding var dragging: Int?
    let commit: (Int) -> Void
    private let thumb: CGFloat = 18
    private let track: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let usable = max(width - thumb, 1)
            let x = { (step: Int) -> CGFloat in thumb / 2 + (count < 2 ? usable / 2 : usable * CGFloat(step) / CGFloat(count - 1)) }
            let nearest = { (position: CGFloat) -> Int in min(max(Int(((position - thumb / 2) / usable * CGFloat(count - 1)).rounded()), 0), count - 1) }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.14)).frame(height: track)
                LinearGradient(colors: gradientColors(colors), startPoint: .leading, endPoint: .trailing)
                    .frame(width: width)
                    .frame(width: x(index), alignment: .leading)
                    .overlay { if reduceMotion == false { RunningStripes(fast: dragging != nil) } }
                    .clipShape(Capsule())
                    .frame(height: track)
                ForEach(0..<count, id: \.self) { step in
                    Circle().fill(step < index ? Color.black.opacity(0.4) : Color.primary.opacity(0.5)).frame(width: 3, height: 3).position(x: x(step), y: thumb / 2)
                }
                Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 2, y: 1).frame(width: thumb, height: thumb).position(x: x(index), y: thumb / 2)
            }
            .animation(.smooth(duration: 0.16), value: index)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragging = nearest($0.location.x) }
                    .onEnded { value in
                        let step = nearest(value.location.x)
                        dragging = nil
                        commit(step)
                    }
            )
        }
        .frame(height: thumb)
    }
}

/// Soft diagonal stripes that run to the right, for the inside of a filled track. They keep their place when they speed up.
private struct RunningStripes: View {
    let fast: Bool
    /// Points a second, and the distance between two stripes.
    private let speed: CGFloat = 16
    private let period: CGFloat = 14
    @State private var anchor = (date: Date.now, phase: CGFloat.zero)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            Canvas { context, size in
                let phase = self.phase(at: timeline.date).truncatingRemainder(dividingBy: period)
                var x = -size.height - period + phase
                while x < size.width + size.height {
                    var stripe = Path()
                    stripe.move(to: CGPoint(x: x, y: size.height))
                    stripe.addLine(to: CGPoint(x: x + period / 2, y: size.height))
                    stripe.addLine(to: CGPoint(x: x + period / 2 + size.height, y: 0))
                    stripe.addLine(to: CGPoint(x: x + size.height, y: 0))
                    context.fill(stripe, with: .color(.white.opacity(0.22)))
                    x += period
                }
            }
        }
        .onChange(of: fast) { was, _ in anchor = (Date.now, phase(at: .now, fast: was)) }
        .allowsHitTesting(false)
    }

    private func phase(at date: Date, fast: Bool? = nil) -> CGFloat {
        anchor.phase + CGFloat(date.timeIntervalSince(anchor.date)) * speed * ((fast ?? self.fast) ? 2.6 : 1)
    }
}

/// A smaller switch than the system's: the colour of the setting as a gradient when on, a white knob that stretches while pressed.
struct GradientSwitchStyle: ToggleStyle {
    let tint: Color
    private let size = CGSize(width: 30, height: 18)
    private let gap: CGFloat = 2

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let knob = size.height - gap * 2
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(on ? AnyShapeStyle(LinearGradient(colors: [tint.mix(with: .white, by: 0.5), tint], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.primary.opacity(0.18)))
                .frame(width: size.width, height: size.height)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.4), radius: 1, y: 0.5).frame(width: knob, height: knob).padding(gap)
                }
                .animation(.smooth(duration: 0.2), value: on)
        }
        .buttonStyle(.plain)
        // VoiceOver reads it as the switch it is
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
