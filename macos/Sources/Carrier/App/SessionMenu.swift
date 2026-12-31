import AppKit
import CarrierCore
import SwiftUI

extension View {
    /// The session's context menu (`sessionMenu`), drawn by `nativeContextMenu`.
    /// `filterWorkspace` is only given by the Sessions home.
    /// `inWindow` is for the lists of the main window (the sidebar and the home): they can mark unread and start a session on the branch; the Archive cannot.
    func sessionContextMenu(_ row: SessionRow, filterWorkspace: ((SessionRow) -> Void)? = nil, inWindow: Bool = false) -> some View {
        modifier(SessionContextMenu(row: row, filterWorkspace: filterWorkspace, inWindow: inWindow))
    }
}

/// What the host refuses (an archive of a session that is working, a title it cannot write) is told in an alert.
private struct SessionContextMenu: ViewModifier {
    let row: SessionRow
    let filterWorkspace: ((SessionRow) -> Void)?
    let inWindow: Bool
    @Environment(SessionActions.self) private var actions

    func body(content: Content) -> some View {
        content.nativeContextMenu(sections)
    }

    private func sections() -> [[NativeMenuItem]] {
        let context = SessionMenuContext(
            marksUnread: inWindow, viewing: WindowController.shared.viewingSession == row.key, startsSessions: inWindow,
            projectKnown: ProjectsHostsModel.shared.rows(ofHost: row.host).contains { $0.path == row.base })
        let sections = sessionMenu(row, canFilter: filterWorkspace != nil, context: context)
        return sections.map { $0.map(nativeItem) }
    }

    private func nativeItem(_ item: SessionMenuItem) -> NativeMenuItem {
        NativeMenuItem(
            title: item.title, image: .symbol(item.icon), action: item.action.map { action in { run(action) } },
            children: item.children.map(nativeItem), destructive: item.destructive, disabledReason: item.disabledReason)
    }

    private func run(_ action: SessionMenuAction) {
        switch action {
        case .stop: refuse { await actions.stop(row.key) }
        case .sleep: refuse { await actions.sleep(row.key) }
        case .pin: WindowController.shared.pin(row.key, true)
        case .unpin: WindowController.shared.pin(row.key, false)
        case .rename:
            if let title = askTitle(row.title) { refuse { await actions.rename(row.key, title) } }
        case .regenerateTitle: refuse { await TitleRegeneration.shared.regenerate(row.key, showing: row.title) { await actions.regeneratedTitle(row.key) } }
        case .openInTerminal(let path): openInTerminal(path)
        case .filterWorkspace, .filterScratch: filterWorkspace?(row)
        case .archive: refuse { await archiveAsking(row, actions) }
        case .restore: refuse { await actions.restore(row.key) }
        case .snooze(let date): WindowController.shared.snooze(row.key, until: date)
        case .unsnooze: WindowController.shared.snooze(row.key, until: nil)
        case .delete: deleteArchived(row, actions)
        case .markUnread: WindowController.shared.setUnread(row.key, true)
        case .markRead: WindowController.shared.setUnread(row.key, false)
        case .newSession(let base, let branch): WindowController.shared.startNewSession(in: base, host: row.host, branch: branch)
        case .openProject(let base): WindowController.shared.showSettings(place: .project(base, host: row.host == ServerChoice.thisMacID ? nil : row.host))
        case .copy(let text):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    private func refuse(_ call: @escaping () async -> String?) {
        Task { if let refusal = await call() { tell(refusal) } }
    }
}

/// Archives the session; one with background processes asks first what the archive stops, and one with none is archived without asking.
/// Nil when it was archived or the person cancelled, else what the host refused.
@MainActor func archiveAsking(_ row: SessionRow, _ actions: SessionActions) async -> String? {
    if let question = archiveStopsQuestion(row), ask(question) == false { return nil }
    return await actions.archive(row.key)
}

/// Deletes a session after asking, unless the person switched the question off and it stops nothing.
@MainActor func deleteArchived(_ row: SessionRow, _ actions: SessionActions) {
    Task {
        switch await actions.confirmDelete(row) {
        case .refused(let refusal): tell(refusal)
        case .ask(let question):
            guard ask(question) else { return }
            fallthrough
        case .proceed:
            if let refusal = await actions.delete(row.key) { tell(refusal) }
        }
    }
}

/// Opens Terminal in the folder.
@MainActor private func openInTerminal(_ path: String) {
    guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return tell(terminalMissingAlert().title) }
    NSWorkspace.shared.open([URL(fileURLWithPath: path)], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
}

/// Asks for a new title in an alert with a field; nil when cancelled or left empty.
@MainActor private func askTitle(_ current: String) -> String? {
    let text = renameSessionAlert()
    let alert = NSAlert()
    alert.messageText = text.title
    let field = NSTextField(string: current)
    field.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
    alert.accessoryView = field
    for button in text.buttons { alert.addButton(withTitle: button) }
    alert.window.initialFirstResponder = field
    NSApp.activate()
    guard alert.runModal() == .alertFirstButtonReturn else { return nil }
    let title = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    return title.isEmpty ? nil : title
}

/// Asks the question in an alert whose first button, the default, does nothing; true when the person chose the destructive one.
@MainActor func ask(_ question: Question) -> Bool { ask(question, destructive: true) }

/// The same, with the second button drawn as destructive only when `destructive` is true: a question that starts something does not warn.
@MainActor func ask(_ question: Question, destructive: Bool) -> Bool { confirms(alert(of: question, destructive: destructive)) }

/// The alert of a question: its first button, the default, does nothing.
@MainActor func alert(of question: Question, destructive: Bool) -> NSAlert {
    let text = questionAlert(question)
    let alert = NSAlert()
    alert.messageText = text.title
    alert.informativeText = text.message ?? ""
    alert.addButton(withTitle: text.buttons[0])
    alert.addButton(withTitle: text.buttons[1]).hasDestructiveAction = destructive
    return alert
}

/// Shows it; true when the person chose the second button.
@MainActor func confirms(_ alert: NSAlert) -> Bool {
    NSApp.activate()
    return alert.runModal() == .alertSecondButtonReturn
}

/// Says what the host refused, in its words.
@MainActor func tell(_ refusal: String) {
    let alert = NSAlert()
    alert.messageText = refusal
    NSApp.activate()
    alert.runModal()
}
