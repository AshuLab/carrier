import CarrierCore
import CarrierUI
import SwiftUI

/// The sheet of Add Remote Host: the address, the optional name, the token and the icon of the Carrier server of another Mac. Add first checks the server (it opens its
/// sessions service and reads its hello), and only a server that answered with that token is kept (its token in the Keychain); it is not made the one in use, the person
/// chooses it in the list. What is wrong is one orange line under the card, in the words of what was typed or of what the server refused (`serverAddProblem`,
/// `serverCheckProblem`), and it goes when a field changes.
struct AddRemoteHostSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pieceTheme) private var theme
    let added: () -> Void
    @State private var address = ""
    @State private var name = ""
    @State private var token = ""
    @State private var icon = HostIcon.carrier
    @State private var problem: String?
    @State private var checking = false

    private var host: String { (try? serverURL(address).get().host) ?? address.trimmingCharacters(in: .whitespaces) }
    private var canAdd: Bool { address.trimmingCharacters(in: .whitespaces).isEmpty == false && token.trimmingCharacters(in: .whitespaces).isEmpty == false && checking == false }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            header
            SettingsDivider()
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                Text(Copy.serversHostDetails()).sectionLabel().padding(.horizontal, Tokens.Space.s4)
                SettingsTabCard {
                    SettingsTabRow(title: Copy.serversAddressTitle(), detail: "", first: true) {
                        TextField("", text: $address, prompt: Text(Copy.serversAddressPlaceholder())).accessibilityLabel(Copy.serversAddressTitle()).settingsField(width: settingsSelectWidth)
                    }
                    SettingsTabRow(title: Copy.serversNameTitle(), detail: "") {
                        TextField("", text: $name, prompt: Text(Copy.serversNamePlaceholder())).accessibilityLabel(Copy.serversNameTitle()).settingsField(width: settingsSelectWidth)
                    }
                    SettingsTabRow(title: Copy.serversTokenTitle(), detail: "") {
                        SecureField("", text: $token, prompt: Text(Copy.serversTokenPlaceholder())).accessibilityLabel(Copy.serversTokenTitle()).settingsField(width: settingsSelectWidth)
                    }
                    SettingsTabRow(title: Copy.serversIconTitle(), detail: "") {
                        ChoicePopUp(
                            label: Copy.serversIconTitle(), options: HostIcon.allCases.map { (value: $0, title: $0.title()) },
                            icons: HostIcon.allCases.map { hostIconImage($0, side: 14, theme: theme) }, selection: $icon)
                    }
                }
                note
            }
            .padding(.horizontal, Tokens.Space.s18).padding(.top, Tokens.Space.s14).padding(.bottom, Tokens.Space.s12)
            SettingsDivider()
            HStack(spacing: Tokens.Space.s8) {
                Spacer(minLength: Tokens.Space.none)
                Button { dismiss() } label: { Text(Copy.serversCancel()) }.buttonStyle(SecondaryCapsuleButtonStyle()).keyboardShortcut(.cancelAction)
                Button { add() } label: {
                    HStack(spacing: Tokens.Space.s6) {
                        if checking { ProgressView().controlSize(.small) }
                        Text(checking ? Copy.serversAddChecking() : Copy.serversAdd())
                    }
                }
                .buttonStyle(PrimaryCapsuleButtonStyle()).keyboardShortcut(.defaultAction).disabled(canAdd == false)
            }
            .padding(.horizontal, Tokens.Space.s18).padding(.vertical, Tokens.Space.s12)
        }
        // as wide as the content needs and as tall: a sheet that fills the window leaves its few rows floating in the middle
        .frame(width: 460).fixedSize(horizontal: false, vertical: true)
        .writingToolsBehavior(.disabled)
        // a sheet opened from a page that is a form inherits that, and a select outside a form draws the system's box at rest: the sheet is a column of cards, and its
        // select takes the face of the others (words and chevrons, the box under the pointer)
        .environment(\.settingsForm, false)
        .onChange(of: address) { problem = nil }
        .onChange(of: name) { problem = nil }
        .onChange(of: token) { problem = nil }
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.s12) {
            Image(nsImage: BrandLogo.mark).renderingMode(.template).resizable().scaledToFit().frame(width: 21).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(theme.accent.mix(with: .black, by: 0.2)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(Copy.serversAddSheetTitle()).scaledFont(15, weight: .semibold)
                Text(Copy.serversAddSheetDetail()).scaledFont(12).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, Tokens.Space.s18).padding(.top, Tokens.Space.s16).padding(.bottom, Tokens.Space.s14)
    }

    /// What is wrong, else that the server is being checked, else how to fill the card.
    @ViewBuilder private var note: some View {
        Group {
            if let problem {
                ProblemLine(text: problem)
            } else if checking {
                Text(Copy.serversChecking(host: host)).foregroundStyle(.secondary)
            } else {
                Text(Copy.serversAddressHelp()).foregroundStyle(.secondary)
            }
        }
        .scaledFont(11).padding(.horizontal, Tokens.Space.s4).fixedSize(horizontal: false, vertical: true)
    }

    private func add() {
        problem = nil
        // what is wrong with what was typed is said at once; the server is asked only for what could be right
        let url: URL
        switch serverURL(address) {
        case .success(let valid): url = valid
        case .failure(let wrong): problem = serverAddProblem(wrong); return
        }
        guard name.trimmingCharacters(in: .whitespacesAndNewlines).count <= 100 else { problem = serverAddProblem(ServerProblem.nameTooLong); return }
        checking = true
        Task { @MainActor in
            do { _ = try await RemoteHostsModel.verify(url: url, token: token) } catch {
                checking = false
                problem = serverCheckProblem(error, host: url.host ?? address)
                return
            }
            do {
                try ServerRegistry.shared.add(name: name, address: address, token: token, icon: icon)
                added()
                dismiss()
            } catch {
                checking = false
                // anything but a mistake in what was typed (the Keychain refusing) is logged, with no token in it
                if error is ServerProblem == false { NSLog("Carrier: adding a server failed: %@", String(describing: error)) }
                problem = serverAddProblem(error)
            }
        }
    }
}
