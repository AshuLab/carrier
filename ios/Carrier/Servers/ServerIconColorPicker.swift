import CarrierCore
import CarrierUI
import SwiftUI

/// Icon and color of a host: the 24 icons and the 15 named colors (or none), with the tile above showing what it will look like. A step of the Edit sheet, which keeps them on Save.
struct ServerIconColorPicker: View {
    @Binding var icon: HostIcon
    @Binding var color: HostColor?
    @State private var picked = 0

    private let columns = [GridItem(.adaptive(minimum: 52), spacing: Tokens.Space.s8)]

    var body: some View {
        List {
            Section {
                ServerTile(icon: icon, color: color, size: AvatarSize(64)).frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
            Section(Copy.phoneServerIcon()) {
                LazyVGrid(columns: columns, spacing: Tokens.Space.s8) {
                    ForEach(HostIcon.allCases, id: \.self) { choice in
                        let on = icon == choice
                        Button { icon = choice; picked += 1 } label: {
                            ServerGlyph(icon: choice, size: 20).frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.07)))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: on ? 1.5 : 0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.title())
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

    private func swatch(_ choice: HostColor?) -> some View {
        let on = color == choice
        return Button { color = choice; picked += 1 } label: {
            Circle().fill(choice?.swatch ?? Color.primary.opacity(0.07)).frame(width: 36, height: 36)
                .overlay { if choice == nil { Glyph(.close, size: 14).foregroundStyle(.secondary) } else if on { Glyph(.check, size: 16, bold: true).foregroundStyle(.white) } }
                .padding(3)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: on ? 2 : 0))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice?.title() ?? Copy.phoneServerColorNone())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
