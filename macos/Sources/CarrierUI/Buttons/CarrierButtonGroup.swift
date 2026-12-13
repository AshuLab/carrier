import CarrierCore
import SwiftUI

/// What a group of buttons sits on.
public enum CarrierButtonGroupSurface: CaseIterable {
    /// On the window's header or toolbar.
    case glass
    /// Inside a page or a card.
    case fill
    /// No capsule: inside something that already is one.
    case plain
}

/// Buttons that belong together, on one capsule with a hairline between each two (`SeparatedButtons`). Its buttons are ghost ones of the group's size
/// unless one says otherwise (`.buttonStyle(.carrier(.ghost, size: .toolbar, selected: true))`).
public struct CarrierButtonGroup<Content: View>: View {
    let size: CarrierButtonStyle.Size
    let surface: CarrierButtonGroupSurface
    let corners: CarrierButtonStyle.Corners
    let content: Content

    public init(size: CarrierButtonStyle.Size = .toolbar, surface: CarrierButtonGroupSurface = .glass, corners: CarrierButtonStyle.Corners = .capsule, @ViewBuilder content: () -> Content) {
        self.size = size
        self.surface = surface
        self.corners = corners
        self.content = content()
    }

    public var body: some View {
        let row = SeparatedButtons(height: size.glyph) { content }
            .buttonStyle(CarrierButtonStyle(.ghost, size: size))
            .environment(\.carrierGroup, corners)
            .padding(.horizontal, Tokens.Space.s3)
            .frame(height: size.height)
        let shape = RoundedRectangle(cornerRadius: corners == .capsule ? size.height / 2 : size.radius)
        switch surface {
        case .glass: row.glassSurface(in: shape)
        case .fill: row.background(shape.fill(Color.primary.opacity(0.09)))
        case .plain: row
        }
    }
}
