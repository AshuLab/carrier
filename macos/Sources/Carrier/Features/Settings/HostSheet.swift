import CarrierCore
import CarrierUI
import SwiftUI

/// The View sheet of a server added (docs/macos/settings-servers.md): its details to edit (address, name, token,
/// icon) and what can be done with it: Remove, with its confirmation in the footer, Check again, Cancel and Save. What is wrong is the alert under the header, in
/// the words of `remoteHostRows`, and what is wrong with what was typed is the line under the card (`serverAddProblem`). A token is never shown: its field is empty
/// and a token typed replaces the one kept.
struct HostSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pieceTheme) private var theme
    let record: ServerRecord
    let saved: () -> Void
    let removed: () -> Void
    private let hosts = RemoteHostsModel.shared
    @State private var address: String
    @State private var name: String
    @State private var token = ""
    @State private var icon: HostIcon
    /// Whether the host's sessions notify (the opposite of a mute): kept with Save, like the rest of the sheet.
    @State private var notifies: Bool
    @State private var problem: String?
    @State private var confirming = false
    @State private var users: HostUsers?
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    init(record: ServerRecord, saved: @escaping () -> Void, removed: @escaping () -> Void) {
        self.record = record
        self.saved = saved
        self.removed = removed
        _address = State(initialValue: record.url.absoluteString)
        _name = State(initialValue: record.name)
        _icon = State(initialValue: record.icon)
        _notifies = State(initialValue: AppPreferences().isMuted(record.id.uuidString, among: AllSessions.shared.labels) == false)
    }

    private var row: RemoteHostRow { remoteHostRows(records: [record], reach: hosts.reach, appVersion: Self.appVersion)[0] }
    private var hasToken: Bool { ServerRegistry.shared.hasToken(for: record) }

    var body: some View {
        let row = row
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            header(row)
            SettingsDivider()
            VStack(alignment: .leading, spacing: Tokens.Space.s14) {
                if let words = row.problem { AlertView(.warning, line: words) }
                details(row)
                if let problem { ProblemLine(text: problem, size: 11).padding(.horizontal, Tokens.Space.s4) }
                HostUsersGroup(record: record, users: $users)
            }
            .padding(.horizontal, Tokens.Space.s18).padding(.top, Tokens.Space.s14).padding(.bottom, Tokens.Space.s12)
            SettingsDivider()
            footer(row)
        }
        .frame(width: 580).fixedSize(horizontal: false, vertical: true)
        .writingToolsBehavior(.disabled)
        .readUsers(of: record, into: $users)
        // a sheet opened from a page that is a form inherits that, and a select outside a form draws the system's box at rest (see AddRemoteHostSheet)
        .environment(\.settingsForm, false)
        .onChange(of: address) { problem = nil }
        .onChange(of: name) { problem = nil }
        .onChange(of: token) { problem = nil }
    }

    private func header(_ row: RemoteHostRow) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            ServerTile(tone: row.tone, icon: icon, remote: true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(row.title).scaledFont(15, weight: .semibold)
                Text(row.detail).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .padding(.horizontal, Tokens.Space.s18).padding(.top, Tokens.Space.s16).padding(.bottom, Tokens.Space.s14)
    }

    private func details(_ row: RemoteHostRow) -> some View {
        let refused = row.state == .refused
        return SettingsGroup(title: Copy.serversHostDetails()) {
            SettingsTabRow(title: Copy.serversAddressTitle(), detail: "", first: true) {
                TextField("", text: $address, prompt: Text(Copy.serversAddressPlaceholder())).accessibilityLabel(Copy.serversAddressTitle()).settingsField(width: 300)
            }
            SettingsTabRow(title: Copy.serversNameTitle(), detail: Copy.serversNameHelp()) {
                TextField("", text: $name, prompt: Text(Copy.serversNamePlaceholder())).accessibilityLabel(Copy.serversNameTitle()).settingsField(width: 300)
            }
            SettingsTabRow(title: Copy.serversTokenTitle(), detail: hasToken ? Copy.serversTokenSaved() : Copy.serversTokenDetail(), problem: refused ? Copy.serversTokenNeeded() : nil) {
                SecureField("", text: $token, prompt: Text(hasToken && refused == false ? Copy.serversTokenReplace() : Copy.serversTokenPaste()))
                    .accessibilityLabel(Copy.serversTokenTitle()).settingsField(width: 300)
            }
            SettingsTabRow(title: Copy.serversIconTitle(), detail: "") {
                ChoicePopUp(
                    label: Copy.serversIconTitle(), options: HostIcon.allCases.map { (value: $0, title: $0.title()) },
                    icons: HostIcon.allCases.map { hostMenuIconImage($0, side: 14, theme: theme) }, selection: $icon)
            }
            SettingsTabRow(title: Copy.serversNotifyTitle(), detail: Copy.serversNotifyDetail(), wrapsDetail: true) {
                Toggle(Copy.serversNotifyTitle(), isOn: $notifies).labelsHidden().toggleStyle(.switch)
            }
        }
    }

    @ViewBuilder private func footer(_ row: RemoteHostRow) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            if confirming {
                Text(Copy.serversRemoveConfirm(server: record.name)).scaledFont(12).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Tokens.Space.s8)
                Button { confirming = false } label: { Text(Copy.serversKeep()) }.buttonStyle(CarrierButtonStyle()).keyboardShortcut(.cancelAction)
                Button(role: .destructive) { remove() } label: { Text(Copy.serversRemove()) }.buttonStyle(CarrierButtonStyle(.primary))
            } else {
                Button(role: .destructive) { confirming = true } label: { Text(Copy.serversRemoveButton()) }.buttonStyle(CarrierButtonStyle())
                Spacer(minLength: Tokens.Space.none)
                CheckAgainButton(checking: row.state == .checking) { Task { await hosts.check(record) } }
                Button { dismiss() } label: { Text(Copy.serversCancel()) }.buttonStyle(CarrierButtonStyle()).keyboardShortcut(.cancelAction)
                Button { save() } label: { Text(Copy.serversSave()) }
                    .buttonStyle(CarrierButtonStyle(.primary)).keyboardShortcut(.defaultAction).disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(.horizontal, Tokens.Space.s18).padding(.vertical, Tokens.Space.s12)
    }

    private func save() {
        do {
            let kept = try ServerRegistry.shared.update(record, name: name, address: address, token: token, icon: icon)
            AppPreferences().setMuted(notifies == false, host: record.id.uuidString, among: AllSessions.shared.labels)
            if kept != nil { saved() }
            dismiss()
        } catch {
            // anything but a mistake in what was typed (the Keychain refusing) is logged, with no token in it
            if error is ServerProblem == false { NSLog("Carrier: saving a server failed: %@", String(describing: error)) }
            problem = serverAddProblem(error)
        }
    }

    private func remove() {
        HostConnections.shared.remove(record)
        removed()
        dismiss()
    }
}
