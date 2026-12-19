import SwiftUI

/// What a page keeps at the foot of the window, over its scroll: the bar of what is picked. The window draws it outside the scroll, so it is seen wherever the person is
/// in the page, and the scroll gets the room under its last row.
public struct SettingsFoot: Equatable {
    /// What it is of. The view follows its own model, so only a change of this replaces it.
    public let id: String
    public let view: AnyView

    public init(id: String, view: AnyView) { (self.id, self.view) = (id, view) }

    public static func == (a: SettingsFoot, b: SettingsFoot) -> Bool { a.id == b.id }
}

public struct SettingsFootKey: SwiftUI.PreferenceKey {
    public static let defaultValue: SettingsFoot? = nil
    public static func reduce(value: inout SettingsFoot?, nextValue: () -> SettingsFoot?) { value = nextValue() ?? value }
}
