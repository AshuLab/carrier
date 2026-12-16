import CarrierCore
import CarrierUI
import SwiftUI

/// The small outlined capsule beside a session's title (its workspace, "Archived").
struct RowTag: View {
    let text: String

    var body: some View {
        Badge(text, style: .outline, size: .small)
    }
}
