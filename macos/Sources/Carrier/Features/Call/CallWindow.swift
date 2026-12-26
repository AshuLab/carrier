import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The window of a call's conversation, the only place its session shows: made once and kept, with a shell of its own.
@MainActor final class CallWindowController: NSObject, NSWindowDelegate {
    static let shared = CallWindowController()
    let shell = WindowShell()
    private(set) var window: NSWindow?
    private let chrome = WindowChrome()

    var isShown: Bool { window.map { $0.isVisible && $0.isMiniaturized == false && $0.occlusionState.contains(.visible) } ?? false }
    /// Open, whether or not other windows cover it.
    var isOpen: Bool { window?.isVisible == true }
    /// Whether the keyboard is in it, or in a sheet over it.
    var isKey: Bool { window != nil && (NSApp.keyWindow === window || NSApp.keyWindow?.sheetParent === window) }

    func show(_ key: SessionKey) {
        shell.selection = .session(key)
        let window = window ?? makeWindow()
        self.window = window
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let host = NSHostingController(rootView: CallWindowView(model: WindowController.shared.model, shell: shell).environment(Viewing.shared).environment(chrome))
        host.sceneBridgingOptions = []
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.title = Copy.callsOperator()
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 520, height: 420)
        window.delegate = self
        chrome.attach(to: window)
        window.setContentSize(NSSize(width: 720, height: 760))
        window.center()
        _ = window.setFrameAutosaveName("CarrierCallWindow")
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard let self, let window, window.isKeyWindow, event.window === window, (window.firstResponder as? PillTextView)?.takesCommandDown(event) != true,
                let combo = KeyCombo(key: event.charactersIgnoringModifiers ?? "", modifiers: .init(event.modifierFlags)), let action = ShortcutTable().command(for: combo)?.action, case .conversation = action
            else { return event }
            shell.perform(action)
            return nil
        }
        return window
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { WindowController.shared.refreshPace() }

    func windowWillClose(_ notification: Notification) {
        DictationController.shared.stopBoxDictation()
        // `willClose` comes while the window is still on screen
        DispatchQueue.main.async {
            WindowController.shared.refreshPace()
            CallController.shared.settle()
        }
    }
}

/// The conversation as the main window shows one, with its header, its terminal and its files.
private struct CallWindowView: View {
    let model: PanelModel
    let shell: WindowShell
    private let call = CallController.shared
    private let terminals = CarrierTerminalStore.shared
    @Environment(WindowChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Preference.appearanceCards) private var cards
    @AppStorage(Preference.appearanceCardBorder) private var cardBorder
    @AppStorage(Preference.terminalDrawerHeight) private var drawerHeight
    @State private var width: CGFloat = 0

    private var key: SessionKey? { if case .session(let key) = shell.selection { key } else { nil } }
    private var layout: LayoutMetrics { LayoutMetrics(cards: cards, border: cardBorder) }
    private var leadingInset: CGFloat { HeaderMetrics.sidebarToggleLeft(fullScreen: chrome.isFullScreen) - HeaderMetrics.top }

    var body: some View {
        Group { if let key { page(key, row: AllSessions.shared.row(for: key)) } }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .windowCorners(layout)
            .padding(layout.gap)
            .ignoresSafeArea(.container, edges: .top)
            .frame(minWidth: 520, minHeight: 420)
            .background { PanelBackground() }
            .windowBackdrop()
            .themed()
            .environment(model.actions)
            .environment(model)
            .viewsDiagrams()
            .windowSizeShared()
            // a session opened from the header is one of the list: the main window has it
            .onChange(of: shell.selection) { old, new in
                guard case .session(let next) = new, case .session = old, AllSessions.shared.row(for: next)?.call == false else { return }
                shell.selection = old
                WindowController.shared.open(session: next)
            }
    }

    private func page(_ key: SessionKey, row: SessionRow?) -> some View {
        @Bindable var shell = shell
        let files = model.files.model(for: key)
        let showsFiles = row?.unprepared == false && files.isOpen
        return HStack(spacing: Tokens.Space.none) {
            VStack(spacing: layout.gap) {
                ConversationView(
                    key: key, request: shell.conversationRequest, subagents: $shell.subagents, header: $shell.subagentHeader, subagentsList: $shell.subagentsList, processes: $shell.processes, run: $shell.run,
                    forked: { WindowController.shared.open(session: $0) },
                    newSession: { key, words in
                        WindowController.shared.open()
                        model.startNewSession(quoting: words, from: key)
                    }
                )
                .id(key)
                .environment(\.fileExplorer, files)
                .environment(\.promptDraftOrigin, row?.title ?? "")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .windowHeader { _ in header(row, files) }
                .panelCard(layout)
                if let row { drawer(row) }
            }
            .opacity(showsFiles && files.isFilled ? 0 : 1).allowsHitTesting((showsFiles && files.isFilled) == false).accessibilityHidden(showsFiles && files.isFilled)
            if showsFiles {
                FileExplorerSlot(model: files, detailWidth: width, layout: layout, windowButtonsInset: leadingInset) {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { files.isOpen = false }
                }
                .id(key)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    private func header(_ row: SessionRow?, _ files: FileExplorerModel) -> some View {
        WindowHeader(leadingInset: leadingInset) {
            if let open = shell.subagentHeader {
                CarrierButtonGroup { IconButton(icon: .chevronLeft, name: Copy.epicsToolbarBackToConversation(), size: .large) { shell.leaveSubagent() } }
                HeaderTitle(title: open.title, subtitle: open.subtitle(of: row.map { conversationTitle($0) } ?? ""))
            } else {
                HeaderTitle(title: row.map { conversationTitle($0) } ?? Copy.callsOperator(), subtitle: call.active ? Copy.callsNow() : Copy.callsLast())
            }
        } trailing: {
            if let row { SessionHeaderItems(shell: shell, session: row, files: files) }
        }
    }

    @ViewBuilder private func drawer(_ row: SessionRow) -> some View {
        let owner = TerminalOwner.session(row.key)
        if shell.isTerminalDrawerOpen(for: owner) {
            let close = { withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { shell.setTerminalDrawerOpen(false, for: owner) } }
            DrawerCeiling { ceiling in
                TerminalDrawerView(
                    store: terminals, owner: owner, defaultDirectory: row.folder, dismissLabel: Copy.epicsToolbarHideTerminal(),
                    height: Binding(get: { CGFloat(drawerHeight) }, set: { drawerHeight = Double($0) }), maxHeight: ceiling, dismissDrawer: close, autoHideOnEmpty: close)
            }
            .id(owner)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
