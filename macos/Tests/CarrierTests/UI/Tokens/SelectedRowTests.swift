import SwiftUI
import Testing

@testable import CarrierUI

@Suite struct SelectedRowTests {
    private func resolved(_ color: Color) -> Color.Resolved { color.resolve(in: EnvironmentValues()) }

    // the chosen row wears the person's colour, and a darker tone of its group's when it is in one
    @Test func a_row_in_no_group_keeps_the_persons_colour() {
        let theme = PieceTheme.standard
        for dark in [false, true] {
            #expect(theme.selectedRow(dark: dark, group: nil) == theme.selectedRow(dark: dark))
        }
    }

    @Test func a_row_in_a_group_wears_a_darker_tone_of_the_groups_colour() {
        let theme = PieceTheme.standard
        let group = Color(.sRGB, red: 0.64, green: 0.28, blue: 0.33)
        for dark in [false, true] {
            let fill = resolved(theme.selectedRow(dark: dark, group: group))
            let own = resolved(group)
            #expect(fill.red < own.red && fill.green < own.green && fill.blue < own.blue)
            #expect(fill.opacity < 1 && fill.opacity > 0)
            // still the group's hue: red stays the strongest channel
            #expect(fill.red > fill.green && fill.red > fill.blue)
        }
    }
}
