import CarrierCore
import CarrierUI
import SwiftUI

/// A Settings › Terminal row with a slider in the package's own range, shared by the groups that have one (Cursor, Blocks).
/// It stores only what `clamp` allows: points are whole numbers, an opacity goes by hundredths, a time by tenths.
/// A row whose value can follow something else until it is set (the pane's opacity) passes `follow`: a button before the slider that gives it back.
struct TerminalSliderRow: View {
    let id: String
    let title: String
    let detail: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let clamp: (Double) -> Double
    let spoken: String
    var step: Double = 1
    var first = false
    var follow: (title: String, name: String, action: () -> Void)?

    var body: some View {
        let stored = Binding(get: { clamp(value) }, set: { value = clamp(($0 / step).rounded() * step) })
        SettingsTabRow(id: id, title: title, detail: detail, first: first) {
            HStack(spacing: Tokens.Space.s8) {
                if let follow {
                    Button(follow.title, action: follow.action)
                        .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).accessibilityLabel(follow.name)
                }
                Slider(value: stored, in: range)
                    .labelsHidden().frame(width: settingsSliderWidth)
                    .accessibilityLabel(title)
                    .accessibilityValue(spoken)
            }
        }
    }
}
