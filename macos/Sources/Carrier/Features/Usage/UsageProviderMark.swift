import CarrierCore
import CarrierUI
import SwiftUI

/// A provider's logo as an `Avatar`, from the bundled icons; the local servers have none and get a computer.
struct UsageProviderMark: View {
    /// `Claude`, `Codex`, `Antigravity` or `Local`.
    let title: String
    var size: AvatarSize = .sm

    var body: some View {
        Avatar(size: size) { side in
            if ProviderMark.image(title.lowercased()) != nil {
                ProviderMark(name: title.lowercased(), size: side).foregroundStyle(.primary)
            } else {
                Glyph(.desktop, size: side * 0.85).foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
    }
}
