import CarrierCore
import CarrierUI
import SwiftUI

/// What the title of the chat opens: a small card (medium detent) with the session's state and where it runs.
/// The title with its pencil (rename) and Done, the state line, and a grid of tiles: the server, the project, the branch (a tap copies it) and the context.
/// A snoozed session has a block on top that says when it comes back, with Bring back now. `blocks` is the one place a later block goes in.
struct SessionInfoSheet: View {
    let key: SessionKey
    let list: SessionsList
    let model: ConversationModel
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: SessionRow?
    @State private var newTitle = ""
    @State private var branchCopied = false

    var body: some View {
        // a session the list lost (deleted elsewhere) leaves the card empty; the chat says so
        if let row = list.rows.first(where: { $0.key == key }) {
            VStack(alignment: .leading, spacing: Tokens.Space.s12) {
                header(row)
                blocks(row)
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.top, Tokens.Space.s20)
            .frame(maxHeight: .infinity, alignment: .top)
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .alert(Copy.alertRenameTitle(), isPresented: Binding(get: { renaming != nil }, set: { if $0 == false { renaming = nil } }), presenting: renaming) { row in
                TextField("", text: $newTitle)
                Button(Copy.alertCancel(), role: .cancel) {}
                Button(Copy.alertRenameButton()) { list.rename(row.key, to: newTitle) }
            }
        }
    }

    private func header(_ row: SessionRow) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            HStack(spacing: Tokens.Space.s12) {
                Text(TitleRegeneration.shared.title(of: row)).scaledFont(19, weight: .semibold).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    newTitle = row.titled ? row.title : ""
                    renaming = row
                } label: {
                    Image(systemName: "pencil").scaledFont(16).foregroundStyle(.secondary).frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.sessionMenuRename())
                Button(Copy.phoneInfoDone()) { dismiss() }.scaledFont(17, weight: .semibold)
            }
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(stateColor(row)).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).accessibilityHidden(true)
                Text(sessionInfoState(row, now: Date())).scaledFont(13).foregroundStyle(.secondary)
            }
        }
    }

    /// The blocks of the card, top to bottom.
    @ViewBuilder private func blocks(_ row: SessionRow) -> some View {
        if let until = row.snoozedUntil { snoozed(row, until: until) }
        tiles(row)
    }

    private func snoozed(_ row: SessionRow, until: Date) -> some View {
        HStack {
            Label(Copy.sessionSnoozedBack(when: snoozeWhen(until, now: Date())), systemImage: "clock").scaledFont(15, weight: .medium)
            Spacer(minLength: Tokens.Space.s8)
            Button(Copy.phoneInfoBringBack()) { list.snooze(row.key, until: nil) }.scaledFont(15, weight: .semibold)
        }
        .padding(Tokens.Space.s12)
        .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
    }

    private func tiles(_ row: SessionRow) -> some View {
        let host = list.hosts.first { $0.id == row.host }
        return Grid(horizontalSpacing: Tokens.Space.s10, verticalSpacing: Tokens.Space.s10) {
            GridRow {
                tile(Copy.phoneInfoServer()) {
                    HStack(spacing: Tokens.Space.s6) {
                        Circle().fill(host?.status == .connected ? Color.green : Color.gray).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).accessibilityHidden(true)
                        Text(host?.name ?? "").lineLimit(1)
                    }
                }
                tile(Copy.phoneInfoProject()) { Text(row.workspace).lineLimit(1) }
            }
            GridRow {
                branchTile(row)
                contextTile
            }
        }
    }

    @ViewBuilder private func branchTile(_ row: SessionRow) -> some View {
        if let branch = row.branch {
            Button {
                UIPasteboard.general.string = branch
                branchCopied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    branchCopied = false
                }
            } label: {
                tile(Copy.phoneInfoBranch()) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(branchCopied ? Copy.pieceCopied() : branch).lineLimit(1).truncationMode(.middle)
                        Image(systemName: branchCopied ? "checkmark" : "doc.on.doc").scaledFont(12).foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
        } else {
            tile(Copy.phoneInfoBranch()) { Text("–").foregroundStyle(.tertiary) }
        }
    }

    private var contextTile: some View {
        let use = contextUse(model.rows)
        return tile(Copy.phoneInfoContext()) {
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                Text(use?.text() ?? "–").lineLimit(1).foregroundStyle(use == nil ? .tertiary : .primary)
                if let share = use?.share {
                    ProgressView(value: share).tint(Color.accentColor).scaleEffect(y: 0.6)
                }
            }
        }
    }

    private func tile<Content: View>(_ label: String, @ViewBuilder _ value: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            Text(label).scaledFont(12).foregroundStyle(.secondary)
            value().scaledFont(15, weight: .semibold)
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
        .padding(Tokens.Space.s12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
        .accessibilityElement(children: .combine)
    }

    private func stateColor(_ row: SessionRow) -> Color {
        if row.archived { return .gray }
        switch row.status {
        case .working: return .thought
        case .needsYou: return Color(Tokens.Status.attention)
        case .idle, .unread, .asleep: return .gray
        }
    }
}
