import CarrierCore
import CarrierUI
import SwiftUI

/// A page of Settings: the shared groups and rows as the system's grouped list, Reset where the page has many controls, and the row a search
/// chose brought into view and lit for a moment.
struct SettingsPageScreen: View {
    let route: SettingsRoute
    let servers: PhoneServers
    @State private var highlight: String?
    @State private var asksReset = false

    private var page: SettingsPage { route.page }
    private var resets: Bool { page == .appearance || page == .chat || page == .sidebar }
    private var title: String { phonePageTitle(page) }

    var body: some View {
        ScrollViewReader { proxy in
            SettingsPageBody {
                switch page {
                case .appearance: AppearanceSettings()
                case .chat: ChatSettings()
                case .sidebar: SessionListSettings()
                case .about: AboutSettings(servers: servers)
                default: GeneralSettings(keeper: servers.cacheKeeper)
                }
            }
            .environment(\.settingsForm, true)
            .environment(\.settingsPage, page)
            .environment(\.settingsHighlight, highlight)
            .background(Color.themeGrouped)
            .task {
                guard let anchor = route.anchor else { return }
                // the push ends first: a list that is still coming in does not scroll
                try? await Task.sleep(for: .milliseconds(400))
                withAnimation { proxy.scrollTo(anchor, anchor: .center) }
                highlight = anchor
                try? await Task.sleep(for: .seconds(1.5))
                highlight = nil
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if resets {
                Button { asksReset = true } label: { Image(systemName: "arrow.counterclockwise") }
                    .accessibilityLabel(Copy.settingsResetMenu(name: title))
                    .confirmationDialog(Copy.settingsResetTitle(page: title), isPresented: $asksReset, titleVisibility: .visible) {
                        Button(Copy.settingsResetConfirm(), role: .destructive) { AppPreferences().reset(page) }
                        Button(Copy.settingsResetCancel(), role: .cancel) {}
                    } message: {
                        Text(Copy.settingsResetMessage(name: title))
                    }
            }
        }
    }
}
