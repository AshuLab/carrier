import CarrierCore
import CarrierUI
import SwiftUI

/// The Buttons of `CarrierUI/` in the states their catalog entries list.
struct PiecesGalleryButtons: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            GalleryEntry("CarrierButtonGroup", "CarrierButtonGroupSurface") {
                GalleryState(.normal) { CarrierButtonGroup { Button(sample(.action)) {}; Button(sample(.cancel)) {} } }
            }
            GalleryEntry("CarrierButtonStyle") {
                GalleryState(.normal) { Button(sample(.action)) {}.buttonStyle(.carrier(.primary)) }
                GalleryState(.plain) { Button(sample(.action)) {}.buttonStyle(.carrier()) }
            }
            GalleryEntry("IconButton") {
                GalleryState(.normal) { IconButton(icon: .refresh, name: sample(.label), action: {}) }
                GalleryState(.open) { IconButton(icon: .refresh, name: sample(.label), pressed: true, action: {}) }
                GalleryState(.disabled) { IconButton(icon: .refresh, name: sample(.label), enabled: false, why: sample(.hint), action: {}) }
                GalleryState(.large) { IconButton(icon: .refresh, name: sample(.label), size: .large, action: {}) }
                GalleryState(.selected) { IconButton(icon: .refresh, name: sample(.label), pressed: true, filled: true, action: {}) }
                GalleryState(.plain) { IconButton(icon: .refresh, name: sample(.label), size: .toolbar, action: {}).pill() }
            }
            GalleryEntry("CheckButton") {
                GalleryState(.idle) { CheckButton(title: sample(.action), phase: .idle, action: {}) }
                GalleryState(.checking) { CheckButton(title: sample(.action), phase: .checking, action: {}) }
                GalleryState(.done) { CheckButton(title: sample(.action), phase: .done, action: {}) }
                GalleryState(.failed) { CheckButton(title: sample(.action), phase: .failed, action: {}) }
                GalleryState(.quiet) { CheckButton(skin: .text, title: sample(.action), phase: .idle, action: {}) }
            }
            GalleryEntry("ToolbarPillButton") {
                GalleryState(.normal) { ToolbarPillButton(title: sample(.label), icon: .refresh, action: {}).pill() }
                GalleryState(.withBadge) { ToolbarPillButton(title: sample(.label), icon: .refresh, badge: 3, action: {}).pill() }
                GalleryState(.working) { ToolbarPillButton(title: sample(.label), icon: .refresh, spinning: true, action: {}).pill() }
                GalleryState(.disabled) { ToolbarPillButton(title: sample(.label), icon: .refresh, action: {}).pill().disabled(true) }
            }
            GalleryEntry("SeparatedButtons", "PointerSegment") {
                GalleryState(.normal) { SeparatedButtons { IconButton(icon: .chevronLeft, name: sample(.label)) {}; IconButton(icon: .chevronRight, name: sample(.label)) {}; IconButton(icon: .search, name: sample(.label)) {} } }
            }
            GalleryEntry("ToolbarSearchField") {
                GalleryState(.closed) { SearchSample(open: false) }
                GalleryState(.open) { SearchSample(open: true) }
            }
        }
    }
}

private extension View {
    /// A pill of the toolbar sits on glass the caller puts on it.
    func pill() -> some View { glassSurface(in: .capsule) }
}

/// `ToolbarSearchField` asks for a query and a focus the caller owns.
private struct SearchSample: View {
    let open: Bool
    @State private var query: String?
    @FocusState private var focused: Bool

    var body: some View {
        ToolbarSearchField(query: $query, placeholder: sample(.placeholder), focused: $focused)
            .onAppear { query = open ? "" : nil }
    }
}
