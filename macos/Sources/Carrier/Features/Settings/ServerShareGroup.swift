import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's "Connect from another device" group: one switch that turns the remote connection of this Mac's server on, and under it what another device needs, in the order it is
/// asked: how Tailscale stands, the address, the token and, for the way without Tailscale, the SSH line. The words are `Copy.serverShare*`, the rules `ServerShare.swift`; what runs is `ServerShareModel`.
struct ServerShareGroup: View {
    private let model = ServerShareModel.shared
    @State private var copied: String?

    var body: some View {
        let status = model.status
        SettingsGroup(id: "share", title: Copy.serverGroupShare(), footer: footer(status)) {
            SettingsTabRow(id: "share-switch", title: Copy.serverShareTitle(), detail: switchDetail(status), first: true, problem: model.failure) {
                if model.busy {
                    ProgressView().controlSize(.small).accessibilityLabel(Copy.serverShareWorking())
                } else {
                    Toggle(Copy.serverShareTitle(), isOn: Binding(get: { model.running }, set: { on in Task { await model.setSharing(on) } }))
                        .labelsHidden().toggleStyle(.switch).disabled(status == nil)
                }
            }
            if let status {
                tailscaleRow(ServerShareTailscale(status.tailscale))
                if let address = serverShareAddress(status), let listen = status.listen {
                    SettingsTabRow(id: "share-address", title: Copy.serverShareAddressTitle(), detail: Copy.serverShareAddressDetail()) {
                        valueWithCopy(address, id: "address", text: address, mono: true)
                    }
                    SettingsTabRow(id: "share-token", title: Copy.serverShareTokenTitle(), detail: Copy.serverShareTokenDetail()) { tokenControl }
                    SettingsTabRow(id: "share-ssh", title: Copy.serverShareSSHTitle(), detail: ssh(status, listen), mono: true, wrapsDetail: true) {
                        copyButton(id: "ssh", text: ssh(status, listen))
                    }
                }
            }
        }
        .task {
            while Task.isCancelled == false {
                await model.refresh()
                try? await Task.sleep(for: .seconds(10))
            }
        }
        .onDisappear { model.hideToken() }
    }

    private func switchDetail(_ status: ServerShareStatus?) -> String {
        guard let status, status.running, let listen = status.listen else { return Copy.serverShareOff() }
        return status.tailscale.address == listen.host ? Copy.serverShareOnTailscale() : Copy.serverShareOnLoopback()
    }

    /// The warning, and under it how to use SSH when the server is on.
    private func footer(_ status: ServerShareStatus?) -> String {
        guard let status, status.running, let listen = status.listen else { return Copy.serverShareFooter() }
        return Copy.serverShareFooter() + "\n" + Copy.serverShareSSHDetail(port: String(listen.port))
    }

    private func ssh(_ status: ServerShareStatus, _ listen: ServerShareStatus.Listen) -> String {
        serverShareSSHCommand(user: NSUserName(), host: status.tailscale.dnsName ?? ProcessInfo.processInfo.hostName, listen: listen)
    }

    @ViewBuilder private func tailscaleRow(_ state: ServerShareTailscale) -> some View {
        switch state {
        case .running(let name):
            SettingsTabRow(id: "share-tailscale", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleRunning(name: name)) { EmptyView() }
        case .notInstalled:
            SettingsTabRow(id: "share-tailscale", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleMissing(), wrapsDetail: true) {
                if let url = URL(string: "https://tailscale.com/download") { Link(Copy.serverShareGetTailscale(), destination: url) }
            }
        case .signedOut:
            SettingsTabRow(id: "share-tailscale", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleSignedOut(), wrapsDetail: true) { EmptyView() }
        case .stopped:
            SettingsTabRow(id: "share-tailscale", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleStopped(), wrapsDetail: true) { EmptyView() }
        }
    }

    /// The token as dots until it is shown, with Show or Hide and Copy; it is read from its file only when shown or copied.
    private var tokenControl: some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(model.token ?? String(repeating: "•", count: 24)).scaledFont(12, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .trailing)
            Button { if model.token == nil { model.loadToken() } else { model.hideToken() } } label: { Text(model.token == nil ? Copy.serverShareShow() : Copy.serverShareHide()) }
                .buttonStyle(SecondaryCapsuleButtonStyle())
            Button { copyToken() } label: { Text(copied == "token" ? Copy.serverShareCopied() : Copy.serverShareCopy()) }
                .buttonStyle(SecondaryCapsuleButtonStyle())
        }
    }

    private func valueWithCopy(_ value: String, id: String, text: String, mono: Bool) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(value).scaledFont(12, design: mono ? .monospaced : .default).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            copyButton(id: id, text: text)
        }
    }

    private func copyButton(id: String, text: String) -> some View {
        Button { copy(text, id: id) } label: { Text(copied == id ? Copy.serverShareCopied() : Copy.serverShareCopy()) }
            .buttonStyle(SecondaryCapsuleButtonStyle())
    }

    private func copyToken() {
        let wasHidden = model.token == nil
        if wasHidden { model.loadToken() }
        if let token = model.token { copy(token, id: "token") }
        if wasHidden { model.hideToken() }
    }

    private func copy(_ text: String, id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copied == id { copied = nil }
        }
    }
}
