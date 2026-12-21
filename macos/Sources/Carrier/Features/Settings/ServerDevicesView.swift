import CarrierCore
import CarrierUI
import SwiftUI

/// The Devices screen of the Server page: who is connected to this Mac's server, who was here in the last days, who is kept out, and the access token with its Regenerate (docs/adr/server/0109).
/// The words are `ServerDevices.swift`'s in CarrierCore; what runs is `ServerShareModel`.
struct ServerDevicesView: View {
    private let model = ServerShareModel.shared
    @State private var asking: ServerShareStatus.Device?

    var body: some View {
        if let status = model.status {
            let (now, recent, blocked) = (status.connectedDevices, status.recentDevices, status.blocked ?? [])
            SettingsGroup(title: Copy.serverDevicesNow()) {
                if now.isEmpty {
                    SettingsTabRow(title: Copy.serverDevicesConnected(count: 0), detail: Copy.serverDevicesNowEmpty(), first: true) {}
                } else {
                    ForEach(Array(now.enumerated()), id: \.element.id) { index, device in row(device, first: index == 0) }
                }
            }
            .problem(model.devicesFailure ?? status.devicesProblem())
            if recent.isEmpty == false {
                SettingsGroup(title: Copy.serverDevicesRecent()) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, device in row(device, first: index == 0) }
                }
            }
            if blocked.isEmpty == false {
                SettingsGroup(title: Copy.serverDevicesBlocked()) {
                    ForEach(Array(blocked.enumerated()), id: \.element.id) { index, device in
                        SettingsTabRow(
                            title: device.name, detail: Copy.serverDeviceCannotConnect(), first: index == 0,
                            leading: AnyView(ShareTile(tone: .bad) { Glyph(.hand, size: 18).foregroundStyle(.secondary) })
                        ) { ServerAllowButton(device: device) }
                    }
                }
            }
            SettingsGroup(id: "token", title: Copy.serverGroupToken()) { ServerTokenRow(first: true, renews: true) }
                .blockQuestion($asking)
        }
    }

    private func row(_ device: ServerShareStatus.Device, first: Bool) -> some View {
        SettingsTabRow(
            title: device.title(), detail: device.detail(), first: first,
            leading: AnyView(ShareTile(tone: device.connectedAt == nil ? nil : .good) { Glyph(device.icon, size: 18).foregroundStyle(.secondary) }),
            titleAccessory: device.isTunnel ? AnyView(InfoTip(text: Copy.serverDeviceTunnelInfo())) : nil
        ) {
            if device.isTunnel == false { ServerBlockButton(device: device, asking: $asking) }
        }
    }
}

/// Block…, which asks before it does (`blockQuestion`).
struct ServerBlockButton: View {
    let device: ServerShareStatus.Device
    @Binding var asking: ServerShareStatus.Device?

    var body: some View {
        Button { asking = device } label: { Text(Copy.serverDeviceBlock()) }.buttonStyle(CarrierButtonStyle()).disabled(ServerShareModel.shared.busy)
            .accessibilityLabel(Copy.serverBlockConfirm() + ", " + device.title())
    }
}

/// Allow, which lets a blocked device back in at once: there is nothing to lose, so it does not ask.
struct ServerAllowButton: View {
    let device: ServerShareStatus.BlockedDevice

    var body: some View {
        Button { Task { await ServerShareModel.shared.allow(device) } } label: { Text(Copy.serverDeviceAllow()) }.buttonStyle(CarrierButtonStyle()).disabled(ServerShareModel.shared.busy)
            .accessibilityLabel(Copy.serverDeviceAllow() + ", " + device.name)
    }
}

extension View {
    /// The question before `device` is kept out, and the blocking when the person says yes.
    func blockQuestion(_ device: Binding<ServerShareStatus.Device?>) -> some View {
        confirmationDialog(
            Copy.serverBlockTitle(name: device.wrappedValue?.title() ?? ""), isPresented: Binding(get: { device.wrappedValue != nil }, set: { if $0 == false { device.wrappedValue = nil } }),
            titleVisibility: .visible, presenting: device.wrappedValue
        ) { chosen in
            Button(Copy.serverBlockConfirm(), role: .destructive) { Task { await ServerShareModel.shared.block(chosen) } }
            Button(Copy.serverCancel(), role: .cancel) {}
        } message: { chosen in Text(chosen.blockMessage()) }
    }
}
