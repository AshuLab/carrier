#if !CARRIER_RELEASE
import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The window of the development build where a component is looked at on its own: opened by Window › Components, made once and kept.
@MainActor final class ComponentsWindowController {
    static let shared = ComponentsWindowController()
    private var window: NSWindow?

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let host = NSHostingController(rootView: ComponentsRoot().themed())
        host.sceneBridgingOptions = .all
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.title = Copy.componentsTitle()
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 1280, height: 800))
        window.center()
        _ = window.setFrameAutosaveName("CarrierComponentsWindow")
        return window
    }
}

/// The components by name on the left, filtered by the search, and the chosen one's variants on the right.
private struct ComponentsRoot: View {
    @Environment(\.colorScheme) private var windowScheme
    @Environment(\.pieceTheme) private var window
    @State private var chosen: Bool?
    @State private var page = ComponentPage.button
    @State private var query = ""

    private var dark: Bool { chosen ?? (windowScheme == .dark) }

    private var found: [ComponentPage] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        return ComponentPage.allCases.filter { wanted.isEmpty || $0.name.localizedCaseInsensitiveContains(wanted) }
    }

    var body: some View {
        // the surfaces of the scheme that is chosen: `AppTheme` is the whole app's, and this choice is this window's alone
        let preferences = AppPreferences()
        let surfaces = themeSurfaces(preferences.theme, scheme: dark ? .dark : .light, accent: preferences.accent, tint: preferences.tint, translucent: false)
        NavigationSplitView {
            Group {
                if found.isEmpty {
                    EmptyStateView.noResults(query: query) { query = "" }.frame(maxHeight: .infinity, alignment: .top)
                } else {
                    List(found, selection: Binding(get: { page }, set: { if let next = $0 { page = next } })) { Text($0.name).tag($0) }
                        .listStyle(.sidebar).scrollContentBackground(.hidden)
                }
            }
            .background(Color(surfaces.sidebar))
            .searchable(text: $query, placement: .sidebar, prompt: Copy.componentsSearchPrompt())
            .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            Group {
                if page.isForm {
                    ComponentVariants(page: page)
                } else {
                    ScrollView {
                        ComponentVariants(page: page).padding(Tokens.Space.s30).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .background(Color(surfaces.window), ignoresSafeAreaEdges: .all)
            .navigationTitle(page.name)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    SegmentedChoice(
                        options: [(value: false, title: Copy.piecesScheme(which: .light), icon: nil), (value: true, title: Copy.piecesScheme(which: .dark), icon: nil)],
                        selection: Binding(get: { dark }, set: { chosen = $0 }))
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .environment(\.pieceTheme, PieceTheme(surfaces: surfaces, iconWeight: window.iconWeight, iconSet: window.iconSet, fileIconSet: window.fileIconSet, statesByShape: window.statesByShape))
        .tint(surfaces.accent.map(Color.init))
        .preferredColorScheme(chosen.map { $0 ? .dark : .light })
        .scaledFont(13)
    }
}
#endif
