import CarrierCore
import SwiftUI

/// What the long press on a session offers: the Mac's menu (`sessionMenu`) with what a phone can do from the list: Pin, Snooze with its options, Mark as unread, Stop, Rename, Archive and Delete, each with the reason
/// beside it when it cannot be done now. The rest of the Mac's menu (a terminal, the paths, a new session in its project) has no place here.
struct SessionMenuView: View {
    let row: SessionRow
    let list: SessionsList
    let rename: () -> Void

    var body: some View {
        let sections = sessionMenu(row, context: SessionMenuContext(marksUnread: true))
            .map { $0.filter { Self.offered($0.action) || $0.children.contains { Self.offered($0.action) } } }
            .filter { $0.isEmpty == false }
        ForEach(Array(sections.enumerated()), id: \.offset) { position, items in
            if position > 0 { Divider() }
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in line(item) }
        }
    }

    private static func offered(_ action: SessionMenuAction?) -> Bool {
        switch action {
        case .stop, .pin, .unpin, .snooze, .unsnooze, .markUnread, .markRead, .rename, .archive, .restore, .delete: true
        default: false
        }
    }

    /// Type-erased: a submenu holds lines again, which an opaque type cannot say.
    private func line(_ item: SessionMenuItem) -> AnyView {
        if item.children.isEmpty {
            return AnyView(
            Button(role: item.destructive ? .destructive : nil) { run(item.action) } label: {
                Label {
                    Text(item.title)
                    if let why = item.disabledReason { Text(why) }
                } icon: {
                    Image(systemName: item.icon)
                }
            }
            .disabled(item.disabledReason != nil))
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
        case .rename: rename()
        case .archive: list.archive(row)
        case .restore: list.restore(row)
        case .delete: list.delete(row)
        default: break
        }
    }
}
