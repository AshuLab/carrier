import CarrierCore
import CarrierUI
import SwiftUI

/// Change Icon & Color… for a host in the sidebar: `ProjectIconPopover` as the terminal list uses it, with an Auto cell for the icon and one for no color. The color is a preference of this
/// app, kept by host id (`SidebarStore.hostColors`), This Mac's included. The icon of a remote host is the one Settings › Remote Hosts edits (`ServerRecord.icon`, `ServerRegistry.setIcon`),
/// so both places follow each other, and only the built-in set (`HostIcon`) is offered, with no upload; This Mac keeps the Carrier mark and offers its color alone, and says so.
struct HostIconPicker: View {
    let host: HostLabel
    let color: ProjectColor?
    let setColor: (ProjectColor?) -> Void
    @Environment(\.pieceTheme) private var theme

    /// The remote host's record, nil for This Mac.
    private var record: ServerRecord? {
        ServerRegistry.shared.choices.lazy.compactMap { choice -> ServerRecord? in
            if case .remote(let record) = choice { record } else { nil }
        }.first { $0.id.uuidString == host.id }
    }

    private func setIcon(_ icon: HostIcon) {
        guard let record else { return }
        ServerRegistry.shared.setIcon(icon, for: record)
    }

    var body: some View {
        let editable = record != nil
        ProjectIconPopover(
            selectedColor: color,
            selectedMark: host.icon.appIcon,
            hasImage: false,
            setColor: setColor,
            setMark: { mark in setIcon(HostIcon.allCases.first { $0.appIcon == mark && mark != nil } ?? .carrier) },
            chooseImage: {},
            reset: {},
            auto: editable ? IconPickerAuto(name: Copy.terminalIconAuto(), glyph: AnyView(hostIconImage(.carrier, side: 15, theme: theme)), choose: { setIcon(.carrier) }) : nil,
            note: editable ? nil : Copy.hostIconThisMacNote(),
            marks: editable ? HostIcon.allCases.compactMap(\.appIcon) : [],
            markName: { mark in (HostIcon.allCases.first { $0.appIcon == mark } ?? .carrier).title() },
            allowsImage: false,
            colorAuto: Copy.hostColorAuto()
        )
        .padding(Tokens.Space.s14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.hostIconPickerLabel(name: host.name))
    }
}
