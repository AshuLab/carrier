#if os(iOS)
import CarrierCore
import SwiftUI
import Testing
import UIKit

@testable import CarrierUI

/// The phone's own text size (Settings > Display > Text Size) reaches Carrier's tokens, under the person's text size in the app.
@MainActor @Suite struct DynamicTypeTests {
    private let scale = TypeScale(percent: 100)

    @Test func a_larger_content_size_gives_a_larger_point_size_for_the_same_token() {
        let small = scale.dynamicSize(15, category: .small)
        let normal = scale.dynamicSize(15, category: .large)
        let large = scale.dynamicSize(15, category: .extraExtraExtraLarge)
        let accessible = scale.dynamicSize(15, category: .accessibilityExtraExtraExtraLarge)
        #expect(small < normal && normal < large && large < accessible)
        // the default category leaves the base alone
        #expect(normal == 15)
    }

    @Test func the_app_text_size_goes_on_top_of_the_phones() {
        let big = TypeScale(percent: 130)
        #expect(big.dynamicSize(15, category: .extraExtraLarge) > scale.dynamicSize(15, category: .extraExtraLarge))
        #expect(big.dynamicSize(15, category: .large) == big.size(15))
    }

    @Test func the_fonts_of_code_and_text_follow_the_phone_too() {
        // the current category in a test is the simulator's own (Large): what `scaled` makes there is the base
        #expect(UIFont.scaled(15).pointSize == TextSize.shared.scale.dynamicSize(15))
        #expect(UIFont.scaledMono(15).pointSize == TextSize.shared.scale.dynamicSize(15))
        #expect(UIFont.code(12).pointSize == TextSize.shared.scale.dynamicSize(12))
    }
}
#endif
