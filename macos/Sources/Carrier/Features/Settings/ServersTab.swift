import CarrierCore
import CarrierUI
import SwiftUI

/// The Servers page of Settings (docs/macos/settings-servers.md): which server the app uses, and the servers of other Macs it can add and
/// remove. The rows and the words are `serverRows` and `serverAddProblem`; what is kept is `ServerRegistry.shared` (docs/adr/server/0069).
/// Choosing a server moves the sessions and their chat at once: the list is asked again and the sessions service is looked at again.
struct ServersTabView: View {
    @State private var rows = Self.current()
    @State private var name = ""
    @State private var address = ""
    @State private var token = ""
    /// What is wrong with what was typed, or why the server was not added; cleared by the next change of a field.
    @State private var problem: String?

    private static func current() -> [ServerRow] {
        serverRows(choices: ServerRegistry.shared.choices, active: ServerRegistry.shared.active)
    }

    var body: some View {
        SettingsPageBody {
            SettingsGroup(id: "in-use", title: Copy.serversGroupInUse(), footer: Copy.serversInUseFooter()) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in serverRow(row, first: index == 0) }
            }
            SettingsGroup(id: "add", title: Copy.serversGroupAdd(), footer: Copy.serversAddFooter()) {
                SettingsTabRow(id: "name", title: Copy.serversNameTitle(), detail: Copy.serversNameDetail(), first: true) {
                    TextField("", text: $name, prompt: Text(Copy.serversNamePlaceholder())).accessibilityLabel(Copy.serversNameTitle()).settingsField(width: settingsSelectWidth)
                }
                SettingsTabRow(id: "address", title: Copy.serversAddressTitle(), detail: Copy.serversAddressDetail()) {
                    TextField("", text: $address, prompt: Text(Copy.serversAddressPlaceholder())).accessibilityLabel(Copy.serversAddressTitle()).settingsField(width: settingsSelectWidth)
                }
                SettingsTabRow(id: "token", title: Copy.serversTokenTitle(), detail: Copy.serversTokenDetail()) {
                    SecureField("", text: $token, prompt: Text(Copy.serversTokenPlaceholder())).accessibilityLabel(Copy.serversTokenTitle()).settingsField(width: settingsSelectWidth)
                }
                HStack(alignment: .center, spacing: Tokens.Space.s12) {
                    if let problem { ProblemLine(text: problem) }
                    Spacer(minLength: Tokens.Space.s8)
                    Button { add() } label: { Label(Copy.serversAdd(), icon: .plus).labelStyle(.titleAndIcon) }.buttonStyle(PrimaryCapsuleButtonStyle())
                }
                .padding(.vertical, Tokens.Space.s4)
            }
        }
        .writingToolsBehavior(.disabled)
        .onAppear { rows = Self.current() }
        .onChange(of: name) { problem = nil }
        .onChange(of: address) { problem = nil }
        .onChange(of: token) { problem = nil }
    }

    /// A row is clickable all over and chooses its server; Remove inside it keeps its own click. The server in use has the mark.
    private func serverRow(_ row: ServerRow, first: Bool) -> some View {
        SettingsTabRow(title: row.title, detail: row.detail, first: first) {
            HStack(spacing: Tokens.Space.s10) {
                if let record = row.record {
                    Button { remove(record, wasInUse: row.isChosen) } label: { Label(Copy.serversRemove(), icon: .trash).labelStyle(.titleAndIcon) }
                        .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).accessibilityLabel(Copy.serversRemoveNamed(server: row.title))
                }
                // the same slot in every row, so the marks line up whether or not a row has Remove
                ZStack { if row.isChosen { ChosenMark() } }.frame(width: 18, height: 18)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { choose(row) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(row.isChosen ? .isSelected : [])
        .accessibilityAction(named: Copy.serversUseHint()) { choose(row) }
    }

    private func choose(_ row: ServerRow) {
        guard row.isChosen == false else { return }
        ServerRegistry.shared.select(row.choice)
        changedServer()
    }

    private func remove(_ record: ServerRecord, wasInUse: Bool) {
        ServerRegistry.shared.remove(record)
        if wasInUse { changedServer() } else { rows = Self.current() }
    }

    /// The server in use is another: show it, ask it for the sessions and look at its sessions service.
    private func changedServer() {
        rows = Self.current()
        SessionsClient().refreshSessions(archived: false)
        SessionsHostStarter.shared.checkAtOpen()
    }

    /// Adds the server with the token typed and clears the form; the new server is not made the one in use.
    private func add() {
        do {
            try ServerRegistry.shared.add(name: name, address: address, token: token)
            (name, address, token) = ("", "", "")
            problem = nil
            rows = Self.current()
        } catch {
            // a mistake in what was typed is expected; anything else (the Keychain refusing) is logged, with no token in it
            if error is ServerProblem == false { NSLog("Carrier: adding a server failed: %@", String(describing: error)) }
            problem = serverAddProblem(error)
        }
    }
}
