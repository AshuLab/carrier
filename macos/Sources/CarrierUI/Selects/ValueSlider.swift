import CarrierCore
import SwiftUI

/// A slider with its value always in view at the right. When it moves by steps and has from 2 to 20 values, a mark sits under the track at each one;
/// with more values (or none, for a slider that moves smoothly) it has no marks, as they would be a fence.
public struct ValueSlider: View {
    /// The most values a slider can have and still show a mark for each.
    public static let maxMarks = 20
    /// Room the value gets at the right, enough for "100%" and "21:1" in the numerals' width.
    static let valueWidth: CGFloat = 52

    let value: Binding<Double>
    let range: ClosedRange<Double>
    let step: Double?
    let shown: String
    let name: String
    let spoken: String

    /// `step` is nil for a slider that moves smoothly; `shown` is the value as it reads at the right; `spoken` is what VoiceOver says for it.
    public init(value: Binding<Double>, range: ClosedRange<Double>, step: Double? = nil, shown: String, name: String, spoken: String) {
        (self.value, self.range, self.step, self.shown, self.name, self.spoken) = (value, range, step, shown, name, spoken)
    }

    /// How many values the slider has, nil when it moves smoothly.
    static func valueCount(range: ClosedRange<Double>, step: Double?) -> Int? {
        guard let step, step > 0 else { return nil }
        return Int(((range.upperBound - range.lowerBound) / step).rounded()) + 1
    }

    /// The values that get a mark: all of them for 2 to `maxMarks`; for more, or a slider that moves smoothly, the first, the middle and the last.
    static func marks(range: ClosedRange<Double>, step: Double?) -> [Double] {
        if let step, let count = valueCount(range: range, step: step), (2...maxMarks).contains(count) {
            return (0..<count).map { range.lowerBound + Double($0) * step }
        }
        let middle = snap((range.lowerBound + range.upperBound) / 2, range: range, step: step)
        return [range.lowerBound, middle, range.upperBound]
    }

    /// `value` on the step it is nearest to, inside the range.
    static func snap(_ value: Double, range: ClosedRange<Double>, step: Double?) -> Double {
        guard let step, step > 0 else { return min(max(value, range.lowerBound), range.upperBound) }
        return min(max(range.lowerBound + ((value - range.lowerBound) / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    public var body: some View {
        let marks = Self.marks(range: range, step: step)
        HStack(spacing: Tokens.Space.s8) {
            // always the slider with its own marks: the one that takes a `step` draws a mark per step, however many
            Slider(value: snapped, in: range, label: { Text(name) }, ticks: { SliderTickContentForEach(marks, id: \.self) { SliderTick($0) } })
                .labelsHidden()
                .accessibilityLabel(name).accessibilityValue(spoken)
            Text(shown)
                .scaledFont(12).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: Self.valueWidth, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    /// The value on the step it is nearest to, so that the thumb stops on the steps.
    private var snapped: Binding<Double> {
        Binding(get: { value.wrappedValue }, set: { value.wrappedValue = Self.snap($0, range: range, step: step) })
    }
}
