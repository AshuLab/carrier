import CarrierCore
import CarrierUI
import SwiftUI

/// A new session's screen on a stack: the chat of its draft, and of the session once it is sent (`ChatScreen(new:)`).
struct NewChatRoute: Hashable {
    /// The chat the route shows: a cancelled preparation puts another in it, which a screen made again has to find.
    @MainActor final class Place {
        var chat: NewChat
        init(_ chat: NewChat) { self.chat = chat }
    }

    let place: Place
    @MainActor init(chat: NewChat) { place = Place(chat) }
    static func == (lhs: NewChatRoute, rhs: NewChatRoute) -> Bool { lhs.place === rhs.place }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(place)) }
}

/// A screen pushed in the picker's sheet.
enum PickerRoute: Hashable {
    /// A folder of the browser; nil is the first one, which the browser works out.
    case folder(String?)
    case newProject(host: String)

    /// What the `+` asks the sheet to open.
    enum Start {
        case folder(host: String)
        case newProject(host: String)
    }
}

/// A new session starts in a sheet that asks where (`ProjectPickerView`): it opens at part of the screen, and whole for the search, a drag or a screen of the `+` (a folder to open,
/// a new project). What is picked goes to `picked`, and whoever presented the sheet closes it and shows the chat (`RootShell` pushes a new one, `ChatScreen` moves the one it shows).
/// From a server's page the picker offers that server alone.
struct NewSessionFlow: View {
    let servers: PhoneServers
    let picker: NewSessionPicker
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    var current: String?
    /// A screen of the `+` to open on, with no tapping (fixture mode).
    var opening: PickerRoute.Start?
    let picked: (NewChatChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var detent = Self.part
    @State private var path: [PickerRoute] = []
    @State private var browsing: Browsing?

    /// The folder browser of the server the person is opening a folder of, one for all its screens.
    private struct Browsing {
        let host: String
        let browser: FolderBrowserModel
        /// The folder the first screen shows, once worked out.
        var first: String?
    }

    private static let part = PresentationDetent.fraction(0.66)

    var body: some View {
        NavigationStack(path: $path) {
            ProjectPickerView(
                picker: picker, colors: colors, current: current, expanded: Binding(get: { detent == .large }, set: { if $0 { detent = .large } }), pick: picked, open: open,
                close: { dismiss() }
            )
            .connectionCapsuleAbove(servers, only: picker.hosts.count == 1 ? picker.hosts.first?.id : nil)
            .navigationDestination(for: PickerRoute.self) { screen($0) }
        }
        .presentationDetents([Self.part, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onAppear {
            picker.query = ""
            if let opening { open(opening) }
        }
    }

    private func open(_ start: PickerRoute.Start) {
        detent = .large
        switch start {
        case .folder(let host):
            guard let browser = picker.projectsModel(for: host)?.folderBrowser() else { return }
            browsing = Browsing(host: host, browser: browser)
            path = [.folder(nil)]
        case .newProject(let host):
            path = [.newProject(host: host)]
        }
    }

    @ViewBuilder private func screen(_ route: PickerRoute) -> some View {
        switch route {
        case .folder(let folder):
            if let browsing {
                FolderPickerScreen(
                    browser: browsing.browser, path: folder ?? browsing.first, serverName: serverName(browsing.host),
                    enter: { path.append(.folder($0)) }, go: go,
                    use: { if let choice = picker.folderChoice($0, on: browsing.host) { picked(choice) } }
                )
                .task {
                    guard folder == nil, browsing.first == nil else { return }
                    await browsing.browser.start()
                    self.browsing?.first = browsing.browser.selected
                }
            }
        case .newProject(let host):
            if let projects = picker.projectsModel(for: host) {
                NewProjectScreen(projects: projects, serverName: serverName(host)) { picked(.newProject(host: host, name: $0)) }
            }
        }
    }

    private func serverName(_ host: String) -> String { picker.hosts.first { $0.id == host }?.name ?? "" }

    /// A step of the path or a shortcut: back to it when a screen below shows it, else it takes the place of them all.
    private func go(_ folder: String) {
        let shown = path.map { route -> String? in
            if case .folder(let path) = route { return path ?? browsing?.first }
            return nil
        }
        if let at = shown.lastIndex(of: folder) { path.removeSubrange((at + 1)...) } else { path = [.folder(folder)] }
    }
}
