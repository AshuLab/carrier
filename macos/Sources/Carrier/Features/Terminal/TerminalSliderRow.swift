import CarrierCore
import CarrierUI
import SwiftUI

/// A Settings › Terminal row with a slider in the package's own range, shared by the groups that have one.
/// It stores only what `clamp` allows: points are whole numbers, an opacity goes by hundredths, a time by tenths.
struct TerminalSliderRow: View {
    let id: String
    let title: String
    let detail: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let clamp: (Double) -> Double
    let spoken: String
    /// The value as it reads at the right of the slider (`3 pt`, `12 %`).
    let shown: String
    var step: Double = 1
    var first = false
    /// Why the number does nothing as things are: it takes the detail's place and the row is dimmed.
    var off: String? = nil
    /// Called when the person changes the slider or it gets the keyboard focus, never when the pointer is over it.
    var touched: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        let stored = Binding(get: { clamp(value) }, set: { value = clamp(($0 / step).rounded() * step) })
        SettingsTabRow(id: id, title: title, detail: off ?? detail, first: first) {
            ValueSlider(value: stored, range: range, step: step, shown: shown, name: title, spoken: spoken)
                .frame(width: settingsSliderWidth)
                .focused($focused)
                .disabled(off != nil)
        }
        .foregroundStyle(off == nil ? Color.primary : Color.secondary)
        .onChange(of: focused) { if focused { touched() } }
        .onChange(of: value) { touched() }
    }
}
