import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The window of a call's conversation, the only place its session shows: made once and kept, with a shell of its own.
@MainActor final class CallWindowController: NSObject, NSWindowDelegate {
    static let shared = CallWindowController()
    let shell = WindowShell()
    let hostPermissions = HostPermissions()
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

    /// Closes over a call that was deleted.
    func leave(_ key: SessionKey) { if shell.selection == .session(key) { window?.close() } }

    func windowDidChangeOcclusionState(_ notification: Notification) { WindowController.shared.refreshPace() }

    func windowWillClose(_ notification: Notification) {
        DictationController.shared.stopBoxDictation()
        hostPermissions.close()
        // `willClose` comes while the window is still on screen
        DispatchQueue.main.async {
            WindowController.shared.refreshPace()
            CallController.shared.settle()
        }
    }
}

/// The conversation as the main window shows one, with no terminal and no files: a call has no work of its own. Its header goes from call to call.
private struct CallWindowView: View {
    let model: PanelModel
    let shell: WindowShell
    private let call = CallController.shared
    @Environment(WindowChrome.self) private var chrome
    @AppStorage(Preference.appearanceCards) private var cards
    @AppStorage(Preference.appearanceCardBorder) private var cardBorder

    private var key: SessionKey? { if case .session(let key) = shell.selection { key } else { nil } }
    private var layout: LayoutMetrics { LayoutMetrics(cards: cards, border: cardBorder) }
    private var leadingInset: CGFloat { HeaderMetrics.sidebarToggleLeft(fullScreen: chrome.isFullScreen) - layout.margin }

    var body: some View {
        Group { if let key { page(key, row: AllSessions.shared.row(for: key)) } }
            .windowCorners(layout)
            .padding(layout.margin)
            .ignoresSafeArea(.container, edges: .top)
            .frame(minWidth: 520, minHeight: 420)
            .background { PanelBackground() }
            .windowBackdrop()
            .themed()
            .environment(model.actions)
            .environment(model)
            .viewsDiagrams()
            .windowSizeShared()
            .hostPermissionAlerts(CallWindowController.shared.hostPermissions)
            // a session opened from the header is one of the list: the main window has it
            .onChange(of: shell.selection) { old, new in
                guard case .session(let next) = new, case .session = old, AllSessions.shared.row(for: next)?.call == false else { return }
                shell.selection = old
                WindowController.shared.open(session: next)
            }
    }

    private func page(_ key: SessionKey, row: SessionRow?) -> some View {
        @Bindable var shell = shell
        return ConversationView(
            key: key, request: shell.conversationRequest, subagents: $shell.subagents, header: $shell.subagentHeader, subagentsList: $shell.subagentsList, processes: $shell.processes, run: $shell.run, isCall: true,
            forked: { WindowController.shared.open(session: $0) },
            newSession: { key, words in
                WindowController.shared.open()
                model.startNewSession(quoting: words, from: key)
            }
        )
        .id(key)
        .environment(\.promptDraftOrigin, row?.title ?? "")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .windowHeader { _ in header(key, row) }
        .panelCard(layout)
    }

    private func header(_ key: SessionKey, _ row: SessionRow?) -> some View {
        let log = call.log
        let (entry, beside) = (log.first { $0.id == key.id }, callsBeside(key.id, in: log))
        let title = entry?.title() ?? Copy.callsOperator()
        return WindowHeader(leadingInset: leadingInset) {
            if let open = shell.subagentHeader {
                CarrierButtonGroup(size: .regular) { IconButton(icon: .chevronLeft, name: Copy.epicsToolbarBackToConversation(), size: .header) { shell.leaveSubagent() } }
                HeaderTitle(title: open.title, subtitle: open.subtitle(of: title))
            } else {
                CarrierButtonGroup(size: .regular) {
                    IconButton(icon: .chevronLeft, name: Copy.callsOlder(), enabled: beside.older != nil, size: .header) { go(to: beside.older) }
                    IconButton(icon: .chevronRight, name: Copy.callsNewer(), enabled: beside.newer != nil, size: .header) { go(to: beside.newer) }
                }
                HeaderTitle(title: title, subtitle: call.isOn(key) ? Copy.callsNow() : entry?.said ?? Copy.callsNothingSaid())
            }
        } trailing: {
            if let row { SessionHeaderItems(shell: shell, session: row) }
        }
    }

    private func go(to entry: CallEntry?) {
        if let entry, let key { shell.selection = .session(SessionKey(host: key.host, id: entry.id)) }
    }
}
