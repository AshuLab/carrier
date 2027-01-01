import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// Settings in a window of its own (not a sheet over the main one): a sidebar with the pages on the left, the chosen one on the right under a
// toolbar that says which it is, with ‹ › to go back and forward through the pages visited. The main window stays usable beside it.

/// Which page Settings is on and the pages it has been on; the page is remembered for the next time the window opens.
@MainActor @Observable final class SettingsNavigator {
    private(set) var history: SettingsHistory
    /// The place the search took the person to: its page scrolls to it and shows it for a moment, and then lets it go.
    var target: SettingsEntry?

    var page: SettingsPage { history.page }
    /// The page and, inside it, which screen (the Providers page has one for a provider and one for an account of it).
    var place: SettingsPlace { history.current }

    init() {
        history = SettingsHistory(AppPreferences().lastSettingsPage)
    }

    func go(_ page: SettingsPage) { go(SettingsPlace(page)) }

    func go(_ place: SettingsPlace) {
        history.visit(place)
        remember()
    }

    /// Goes to a place the search found: its page, and the row or group on it, or the screen of a provider or an account (each screen on the way
    /// is a place, so back leaves one at a time).
    func open(_ entry: SettingsEntry) {
        go(entry.page)
        for length in entry.path.indices { go(SettingsPlace(entry.page, path: Array(entry.path.prefix(length + 1)))) }
        // a provider or an account has no row of its own on the page to show; a row of a screen is scrolled to once that screen is open
        target = entry.isPage ? nil : entry
    }

    func back() {
        history.back()
        remember()
    }

    func forward() {
        history.forward()
        remember()
    }

    private func remember() { AppPreferences().lastSettingsPage = page }
}

/// The one Settings window: made the first time it is asked for and kept, so it comes back where it was (its place, its size, its page and what was typed and not saved).
/// A kept window goes on running its content when it is closed: `viewing` tells its pages whether someone can see it, for what repeats.
@MainActor final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    /// The smallest the content can be made: the split view's sidebar and a page that still reads. `contentMinSize` is not enough, the hosted split view lets the window go below it.
    static let minContent = NSSize(width: 950, height: 480)
    private(set) var window: NSWindow?
    private let navigator = SettingsNavigator()
    private let viewing = Viewing()
    /// Not `PollPace.shared`: the pace of the app is the main window's.
    private let pace = PollPace()
    private var watch: WindowVisibility?

    var isShown: Bool { window?.isVisible == true }

    /// `page` nil keeps the one it was left on; `place` is a screen of a page; `parent` is the main window, which a first Settings window centers over.
    func show(_ page: SettingsPage?, place: SettingsPlace? = nil, model: PanelModel, over parent: NSWindow? = nil) {
        if let place { navigator.go(place) } else if let page { navigator.go(page) }
        let window = window ?? makeWindow(model: model, over: parent)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // watched again each time: it says the state now, whatever the closing left
        watch = WindowVisibility(window) { [viewing, pace] in viewing.update(appActive: false, windowShown: $0, asleep: false, lowPower: false, pace: pace) }
    }

    func close() { window?.close() }

    private func makeWindow(model: PanelModel, over parent: NSWindow?) -> NSWindow {
        let host = NSHostingController(rootView: SettingsRoot(model: model, navigator: navigator).themed().environment(viewing))
        // the split view's title and toolbar go to the window, and its content does not size it (as the main window's)
        host.sceneBridgingOptions = .all
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.title = Copy.settingsWindowTitle()
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.delegate = self
        // where it was and how big; the first time, the size of a page that does not need a scroll to be read.
        // The name is accepted even when nothing was saved under it, so a frame too small to be a Settings window (the first time, the host
        // gives it none) or on no screen any more is not used, as the main window's
        _ = window.setFrameAutosaveName("CarrierSettingsWindow")
        let kept = window.contentRect(forFrameRect: window.frame).size
        let usable = kept.width >= Self.minContent.width && kept.height >= Self.minContent.height
            && NSScreen.screens.contains { $0.visibleFrame.intersects(window.frame) }
        if usable == false {
            window.setContentSize(NSSize(width: 1000, height: 660))
            // over the main window, so on the screen the person is using; centered on the main screen when that one is not there to look at
            if let parent, parent.isVisible { window.setFrameOrigin(NSPoint(x: parent.frame.midX - window.frame.width / 2, y: parent.frame.midY - window.frame.height / 2)) } else { window.center() }
        }
        return window
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        let least = sender.frameRect(forContentRect: NSRect(origin: .zero, size: Self.minContent)).size
        return NSSize(width: max(frameSize.width, least.width), height: max(frameSize.height, least.height))
    }

    /// What the person fixed here is what the sessions service needs: look again when they are done.
    func windowWillClose(_ notification: Notification) { SessionsHostStarter.shared.checkAtOpen() }
}

/// The window's content: the sidebar and, in the detail, the chosen page under the toolbar.
struct SettingsRoot: View {
    @Environment(\.pieceTheme) private var theme
    let model: PanelModel
    let navigator: SettingsNavigator
    @Environment(Viewing.self) private var viewing: Viewing?
    /// What the pages take from the main window's model, left as it was while nobody can see this window.
    @State private var shown = LastSeen<(state: ConnectionState?, canReload: Bool, sessions: [SessionRow])>()
    @State private var headerNote: SettingsHeaderNote?
    @State private var query = ""
    @State private var resetter = SettingsReset()
    @State private var saver = SettingsSave()
    @State private var headerAction = SettingsHeaderAction()
    @State private var headerButtons = SettingsHeaderButtons()
    @State private var title: SettingsTitle?
    /// What the menu's Reset in question will reset, while the person is being asked: the name it says and what runs.
    @State private var resetRequest: ResetRequest?

    var body: some View {
        @Bindable var navigator = navigator
        let live = shown.value(seen: viewing?.animates ?? true) { (model.state, model.epics.canReload, model.sessions.rows) }
        NavigationSplitView {
            SettingsSidebar(navigator: navigator, query: $query)
                .searchable(text: $query, placement: .sidebar, prompt: Copy.settingsSearchPrompt())
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 300)
        } detail: {
            SettingsPages(
                state: live.state, canReload: live.canReload, sessions: live.sessions, navigator: navigator, target: $navigator.target, headerNote: $headerNote, title: $title
            )
                .navigationTitle(title?.text ?? navigator.page.title())
                .navigationSubtitle(title?.subtitle ?? navigator.page.detail())
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        CarrierButtonGroup {
                            IconButton(icon: .chevronLeft, name: Copy.settingsBack(), enabled: navigator.history.canGoBack, size: .large, action: navigator.back)
                                .keyboardShortcut("[", modifiers: .command)
                            IconButton(icon: .chevronRight, name: Copy.settingsForward(), enabled: navigator.history.canGoForward, size: .large, action: navigator.forward)
                                .keyboardShortcut("]", modifiers: .command)
                        }
                        // the capsule hides the toolbar's glass, so it has no room at the sidebar's edge
                        .padding(.leading, Tokens.Space.s6)
                    }
                    .sharedBackgroundVisibility(.hidden)
                    if let headerNote { ToolbarItem(placement: .primaryAction) { SettingsNoteView(note: headerNote, pending: ReloadStatus.shared.pending, ask: { ReloadStatus.shared.ask() }) } }
                    if let actionTitle = headerAction.title {
                        ToolbarItem(placement: .primaryAction) {
                            ToolbarPillButton(
                                title: actionTitle,
                                icon: headerAction.icon,
                                iconTint: headerAction.active ? theme.accent : nil
                            ) { headerAction.run?() }
                            .glassSurface(in: .capsule)
                            .help(headerAction.help.isEmpty ? actionTitle : headerAction.help)
                            .accessibilityAddTraits(headerAction.active ? .isSelected : [])
                            .padding(.trailing, Tokens.Space.s10) // a pill that hides the toolbar's glass has no room at the window's edge
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                    // the actions of a screen that has several (Watching): each on its own glass capsule
                    SettingsHeaderButtonItems(buttons: headerButtons)
                    // the save of a screen that edits something (an account): on its own glass pill, as the window's other actions
                    if let saveTitle = saver.title {
                        ToolbarItem(placement: .primaryAction) {
                            Button { saver.run?() } label: { buttonWords(saveTitle, icon: saver.icon, size: 11) }.buttonStyle(.carrier(.glass, size: .regular)).disabled(saver.enabled == false)
                                .padding(.trailing, Tokens.Space.s10)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                    // only on a page that has a Reset: a menu with nothing to do is not drawn
                    if resetter.action != nil {
                        ToolbarItem(placement: .primaryAction) {
                            Menu {
                                // each item names what it resets: the screen that is open, when it has a Reset of its own, and the page it is of
                                let page = navigator.page.title()
                                if let section = resetter.section, let name = title?.text {
                                    Button { resetRequest = ResetRequest(name: name, run: section) } label: { Label(Copy.settingsResetMenu(name: name), systemImage: "arrow.counterclockwise") }
                                    Button { resetRequest = ResetRequest(name: page, run: { resetter.action?() }) } label: { Label(Copy.settingsResetAllMenu(name: page), systemImage: "arrow.counterclockwise") }
                                } else {
                                    Button { resetRequest = ResetRequest(name: page, run: { resetter.action?() }) } label: { Label(Copy.settingsResetMenu(name: page), systemImage: "arrow.counterclockwise") }
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                            }
                            .menuIndicator(.hidden).help(Copy.settingsPageActions())
                        }
                    }
                }
        }
        .environment(\.settingsReset, resetter)
        .environment(\.settingsSave, saver)
        .environment(\.settingsHeaderAction, headerAction)
        .environment(\.settingsHeaderButtons, headerButtons)
        // the session rows of the Sidebar page's preview read what the main window gives its own
        .environment(model.actions)
        .alert(
            Copy.settingsResetTitle(page: resetRequest?.name ?? ""),
            isPresented: Binding(get: { resetRequest != nil }, set: { if $0 == false { resetRequest = nil } }),
            presenting: resetRequest
        ) { request in
            Button(Copy.settingsResetCancel(), role: .cancel) {}
            Button(Copy.settingsResetConfirm(), role: .destructive) { request.run() }
        } message: { request in
            Text(Copy.settingsResetMessage(name: request.name))
        }
        // the size of a Text with no font of its own, so it follows the text size too
        .scaledFont(13)
        // the search finds the providers and accounts of this Mac, which only the host knows
        .task { await ThisMacStores.providers.load() }
        // the pages draw from what the follower keeps: it is started when the app opens, and here too (it does nothing the second time) so no page waits for a start that did not come
        .onAppear { ThisMacStores.follower.start() }
        // a problem appears while the person looks elsewhere: say it to VoiceOver too
        .onChange(of: headerNote) { _, note in
            if let note, note.tone == .problem, note.announces { AccessibilityNotification.Announcement(note.text).post() }
        }
    }
}

/// A Reset the menu offers, once chosen and until the person confirms it or not: `name` is what it resets, in the words of its item and of the question.
private struct ResetRequest {
    let name: String
    let run: () -> Void
}
