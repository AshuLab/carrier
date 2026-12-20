import CarrierCore
import SwiftUI
import UIKit

/// The Mac's menu (`sessionMenu`) with what a phone can do, each item with the reason beside it when it cannot be done now.
/// The list's long press offers Pin, Snooze with its options, Mark as unread, Stop, Rename, Archive and Delete.
/// The chat's `…` (`inChat`) offers the Mac's order and groups without what the box or the list already has (Mark as unread, Stop): Pin, Snooze, Send to sleep, Rename, Regenerate title, New session on its branch, Copy, Archive and Delete.
/// What a phone cannot do (a terminal, the project's settings, the filter) has no place in either.
struct SessionMenuView: View {
    let row: SessionRow
    let list: SessionsList
    var inChat = false
    /// Chat only: what Copy puts on the clipboard was put, to say it, and New session on the branch, which opens the draft.
    var copied: () -> Void = {}
    var newSession: () -> Void = {}
    /// Chat only: the session leaves the screen when this one succeeds (Archive, Delete): called when the person chooses them.
    var leaving: () -> Void = {}
    let rename: () -> Void

    var body: some View {
        let context = SessionMenuContext(marksUnread: inChat == false, viewing: inChat, startsSessions: inChat)
        let sections = sessionMenu(row, context: context)
            .map { $0.filter { offered($0.action) || $0.children.contains { offered($0.action) } } }
            .filter { $0.isEmpty == false }
        ForEach(Array(sections.enumerated()), id: \.offset) { position, items in
            if position > 0 { Divider() }
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in line(item) }
        }
    }

    private func offered(_ action: SessionMenuAction?) -> Bool {
        switch action {
        case .pin, .unpin, .snooze, .unsnooze, .rename, .archive, .restore, .delete: true
        case .stop, .markUnread, .markRead: inChat == false
        case .sleep, .regenerateTitle, .newSession, .copy: inChat
        default: false
        }
    }

    /// In the chat the box already says what the session does, so the reason is that word ("Working", as the design has it) and not the sentence the list gives; one that is no state (background work) keeps its sentence.
    private func short(_ reason: String) -> String {
        guard inChat else { return reason }
        if row.state == .working { return Copy.sessionStatusWorking() }
        if row.state == .waiting { return Copy.sessionWaitingForYou() }
        return reason
    }

    /// Type-erased: a submenu holds lines again, which an opaque type cannot say.
    private func line(_ item: SessionMenuItem) -> AnyView {
        if item.children.isEmpty {
            return AnyView(
            Button(role: item.destructive ? .destructive : nil) { run(item.action) } label: {
                Label {
                    // a native menu draws a second Text as part of the title, so the reason goes under it on its own line
                    Text(item.disabledReason.map { "\(item.title)\n\(short($0))" } ?? item.title)
                } icon: {
                    Image(systemName: item.icon)
                }
            }
            .disabled(item.disabledReason != nil))
        } else if let why = item.children.first?.disabledReason, item.children.allSatisfy({ $0.disabledReason != nil }) {
            // a submenu whose every option is off (Snooze while it works) is off itself, with the reason beside it
            return AnyView(
            Button {} label: {
                Label {
                    Text("\(item.title)\n\(short(why))")
                } icon: {
                    Image(systemName: item.icon)
                }
            }
            .disabled(true))
        } else {
            return AnyView(Menu {
                ForEach(Array(item.children.enumerated()), id: \.offset) { _, child in line(child) }
            } label: {
                Label(item.title, systemImage: item.icon)
            })
        }
    }

    private func run(_ action: SessionMenuAction?) {
        switch action {
        case .stop: list.stop(row.key)
        case .pin: list.pin(row.key, true)
        case .unpin: list.pin(row.key, false)
        case .snooze(let until): list.snooze(row.key, until: until)
        case .unsnooze: list.snooze(row.key, until: nil)
        case .markUnread: list.setUnread(row.key, true)
        case .markRead: list.setUnread(row.key, false)
        case .sleep: list.sleep(row.key)
        case .regenerateTitle: list.regenerateTitle(row.key)
        case .rename: rename()
        case .archive:
            leaving()
            list.archive(row)
        case .restore: list.restore(row)
        case .delete:
            leaving()
            list.delete(row)
        case .newSession: newSession()
        case .copy(let text):
            UIPasteboard.general.string = text
            copied()
        default: break
        }
    }
}
