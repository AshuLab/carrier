#if os(iOS)
import CarrierCore
import SwiftUI
import UIKit

/// The iPhone's side of `PieceTheme`: the accent of the system.
extension PieceTheme {
    /// The system's tint, as it is in `scheme`.
    static func systemAccent(_ scheme: ThemeScheme) -> RGBA {
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        guard UIColor.tintColor.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return RGBA(hex: scheme == .dark ? Tokens.Accent.system.dark : Tokens.Accent.system.light)
        }
        return RGBA(red: red, green: green, blue: blue)
    }
}
#endif
