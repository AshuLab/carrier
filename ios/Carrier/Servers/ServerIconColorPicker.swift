import CarrierCore
import CarrierUI
import SwiftUI

/// Icon and color of a server: the 24 icons and the 15 named colors (or none), kept as they are tapped, with the tile above showing what the server will look like.
struct ServerIconColorPicker: View {
    /// The picker as a step of the Servers view's stack, so it can be opened by its server's id.
    struct Route: Hashable { let id: String }

    let record: ServerRecord
    @State private var picked = 0

    private let columns = [GridItem(.adaptive(minimum: 52), spacing: Tokens.Space.s8)]

    var body: some View {
        List {
            Section {
                ServerTile(icon: record.icon, color: record.color, size: AvatarSize(64)).frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
            Section(Copy.phoneServerIcon()) {
                LazyVGrid(columns: columns, spacing: Tokens.Space.s8) {
                    ForEach(HostIcon.allCases, id: \.self) { icon in
                        let on = record.icon == icon
                        Button { ServerRegistry.shared.setIcon(icon, for: record); picked += 1 } label: {
                            ServerGlyph(icon: icon, size: 20).frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.07)))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: on ? 1.5 : 0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(icon.title())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.vertical, Tokens.Space.s4)
            }
            .listRowBackground(ServersView.card)
            Section(Copy.phoneServerColor()) {
                LazyVGrid(columns: columns, spacing: Tokens.Space.s8) {
                    swatch(nil)
                    ForEach(HostColor.allCases, id: \.self) { swatch($0) }
                }
                .padding(.vertical, Tokens.Space.s4)
            }
            .listRowBackground(ServersView.card)
        }
        .scrollContentBackground(.hidden)
        .themedWindowBackground()
        .navigationTitle(Copy.phoneServerIconColor())
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: picked)
    }

    private func swatch(_ color: HostColor?) -> some View {
        let on = record.color == color
        return Button { ServerRegistry.shared.setColor(color, for: record); picked += 1 } label: {
            Circle().fill(color?.swatch ?? Color.primary.opacity(0.07)).frame(width: 36, height: 36)
                .overlay { if color == nil { Glyph(.close, size: 14).foregroundStyle(.secondary) } else if on { Glyph(.check, size: 16, bold: true).foregroundStyle(.white) } }
                .padding(3)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: on ? 2 : 0))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(color?.title() ?? Copy.phoneServerColorNone())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
