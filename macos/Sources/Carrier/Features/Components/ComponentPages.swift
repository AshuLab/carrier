#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// A made-up sentence or word in the language of the app, so that what a component does with words can be seen.
func sample(_ which: Copy.PieceSample) -> String { Copy.pieceSample(which: which) }

/// A component the window lists, by the name of its type.
enum ComponentPage: String, CaseIterable, Identifiable {
    case button = "CarrierButtonStyle"
    case buttonGroup = "CarrierButtonGroup"
    case emptyStateView = "EmptyStateView"
    case alertView = "AlertView"

    var id: Self { self }
    var name: String { rawValue }
}

/// The variants of one component, with made-up words, each under the parameters that make it.
struct ComponentVariants: View {
    let page: ComponentPage

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s32) {
            switch page {
            case .button: ComponentButtonVariants()
            case .buttonGroup: ComponentButtonGroupVariants()
            case .emptyStateView: ComponentEmptyStateVariants()
            case .alertView: ComponentAlertVariants()
            }
        }
    }
}
#endif
