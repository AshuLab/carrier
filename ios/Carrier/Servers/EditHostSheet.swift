import CarrierCore
import CarrierUI
import SwiftUI

/// Edit host: a form kept until Save (`RemoteHostDraft`, written as the Mac's sheet does), with Cancel asking before it drops a change. A saved token is never shown: an empty field keeps it.
/// Calls is a page of its own, which the host keeps as each thing is chosen: Save and Cancel are not about it.
struct EditHostSheet: View {
    let record: ServerRecord
    /// The host answers 401: the token field says so.
    let needsToken: Bool
    let removed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RemoteHostDraft
    @State private var problem: String?
    @State private var discarding = false
    @State private var removing: ServerRecord?
    @State private var choosingIcon: Bool
    @State private var choosingCalls: Bool
    @FocusState private var field: Field?
    /// The labels' column, which grows with the text size.
    @ScaledMetric private var labelWidth: CGFloat = 76

    private enum Field { case name, address, token }

    init(record: ServerRecord, needsToken: Bool, openIcon: Bool = false, openCalls: Bool = false, removed: @escaping () -> Void) {
        (self.record, self.needsToken, self.removed) = (record, needsToken, removed)
        _draft = State(initialValue: RemoteHostDraft(record))
        _choosingIcon = State(initialValue: openIcon)
        _choosingCalls = State(initialValue: openCalls)
    }

    private var changed: Bool { draft != RemoteHostDraft(record) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    host
                    Section { NavigationLink(Copy.settingsPageCalls()) { HostCallsPage(record) } }
                    Section {
                        Toggle(isOn: $draft.shown) {
                            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                                Text(Copy.phoneServerShow())
                                Text(Copy.phoneEditShowLine()).scaledFont(12).foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        header(Copy.phoneEditOnThisPhone())
                    }
                    Section {
                        Button(Copy.phoneServerRemove(), role: .destructive) { removing = record }
                    }
                }
                .themedRows()
            }
            .themedList()
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(Copy.phoneEditHost())
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $choosingIcon) { ServerIconColorPicker(icon: $draft.icon, color: $draft.color) }
            .navigationDestination(isPresented: $choosingCalls) { HostCallsPage(record) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Copy.alertCancel()) { if changed { discarding = true } else { dismiss() } }
                        .confirmationDialog(Copy.phoneEditDiscardTitle(), isPresented: $discarding, titleVisibility: .visible) {
                            Button(Copy.phoneEditDiscard(), role: .destructive) { dismiss() }
                            Button(Copy.phoneEditKeep(), role: .cancel) {}
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(Copy.serversSave()) { save() }.disabled(draft.canSave(over: record) == false)
                }
            }
        }
        .interactiveDismissDisabled(changed)
        .removeConfirmation($removing) {
            dismiss()
            removed()
        }
        .onChange(of: draft) { problem = nil }
    }

    private var host: some View {
        Section {
            labeled(Copy.phoneServerName()) {
                TextField(serverHost, text: $draft.name)
                    .textInputAutocapitalization(.words)
                    .focused($field, equals: .name).submitLabel(.next).onSubmit { field = .address }
                    .onChange(of: draft.name) { if draft.name.count > 100 { draft.name = String(draft.name.prefix(100)) } }
                    .accessibilityLabel(Copy.phoneServerName())
            }
            labeled(Copy.phoneServerAddress()) {
                TextField(Copy.serversAddressPlaceholder(), text: $draft.address)
                    .keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($field, equals: .address).submitLabel(.next).onSubmit { field = .token }
                    .accessibilityLabel(Copy.phoneServerAddress())
                if field == .address, draft.address.isEmpty == false {
                    Button { draft.address = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.borderless).accessibilityLabel(Copy.phoneEditClearAddress())
                }
            }
            labeled(Copy.phoneServerSignsInToken()) {
                SecureField(Copy.phoneServerSignsInToken(), text: $draft.token, prompt: tokenPrompt)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($field, equals: .token).submitLabel(.done)
                PasteButton(payloadType: String.self) { draft.token = $0.first ?? draft.token }
                    .buttonBorderShape(.capsule).controlSize(.small)
            }
            NavigationLink {
                ServerIconColorPicker(icon: $draft.icon, color: $draft.color)
            } label: {
                HStack(spacing: Tokens.Space.s10) {
                    Text(Copy.phoneServerIconColor())
                    Spacer(minLength: Tokens.Space.s8)
                    ServerTile(icon: draft.icon, color: draft.color, size: .md)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Copy.phoneServerIconColor())
                .accessibilityValue("\(draft.icon.title()), \(draft.color?.title() ?? Copy.phoneServerColorNone())")
            }
        } header: {
            header(Copy.phoneEditHostSection())
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                if let words = draft.addressProblem.map({ serverAddProblem($0) }) ?? problem { Text(words).foregroundStyle(Color(Tokens.Status.attention)) }
                if needsToken { Text(Copy.phoneEditTokenHint()) }
            }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).scaledFont(13).foregroundStyle(.secondary).textCase(nil)
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Text(title).lineLimit(1).frame(width: labelWidth, alignment: .leading).accessibilityHidden(true)
            content()
        }
    }

    /// What an empty name is called: the address's host.
    private var serverHost: String {
        if case .success(let url) = serverURL(draft.address) { defaultServerName(url) ?? draft.address } else { draft.address }
    }

    private var tokenPrompt: Text {
        if needsToken { return Text(Copy.phoneEditTokenNeeded()).foregroundStyle(Color(Tokens.Status.attention)) }
        return Text(ServerRegistry.shared.hasToken(for: record) ? Copy.phoneEditTokenSaved() : Copy.phoneEditTokenNotNeeded())
    }

    private func save() {
        do {
            try draft.save(over: record)
            dismiss()
        } catch {
            // anything but a mistake in what was typed (the Keychain refusing) is logged, with no token in it
            if error is ServerProblem == false { NSLog("Carrier: saving a remote host failed: %@", String(describing: error)) }
            problem = serverAddProblem(error)
        }
    }
}
