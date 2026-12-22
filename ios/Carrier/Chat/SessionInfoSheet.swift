import CarrierCore
import CarrierUI
import SwiftUI

/// Where "New session on <branch>" starts: the session's project, and its branch when it works in a worktree.
struct NewOnBranch: Identifiable {
    let id = UUID()
    let host: String
    let base: String
    let branch: String?
}

/// What the title of the chat opens: what the session is, and what is made from it (the `…` has what is done with it in the list).
/// Its state and a close button at the top; its name as a field (a tap edits it where it is, Return saves) with the sparkle that writes a new one; where it runs, as a grouped list (the branch copies on a tap); the context on the Usage page's bar; and New session from it.
/// A snoozed session has a block on top that says when it comes back, with Bring back now. `blocks` is the one place a later block goes in.
struct SessionInfoSheet: View {
    let key: SessionKey
    let servers: PhoneServers
    let list: SessionsList
    let model: ConversationModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var name = ""
    @State private var starting: NewOnBranch?
    @State private var branchCopied = false

    var body: some View {
        // a session the list lost (deleted elsewhere) leaves the card empty; the chat says so
        if let row = list.row(for: key) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s12) {
                    top(row)
                    nameField(row)
                    blocks(row)
                }
                .padding(.horizontal, Tokens.Space.s16).padding(.top, Tokens.Space.s16).padding(.bottom, Tokens.Space.s24)
            }
            .scrollDismissesKeyboard(.interactively)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .sheet(item: $starting) { NewSessionFlow(servers: servers, starting: ($0.host, $0.base, $0.branch)).themed() }
            .onAppear { name = TitleRegeneration.shared.title(of: row) }
            // a new title (the sparkle's, or another device's) comes into the field unless the person is writing in it
            .onChange(of: TitleRegeneration.shared.title(of: row)) { _, title in if editing == false { name = title } }
        }
    }

    private func top(_ row: SessionRow) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            Circle().fill(stateColor(row)).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).accessibilityHidden(true)
            Text(sessionInfoState(row, now: Date())).scaledFont(13).foregroundStyle(.secondary)
            Spacer(minLength: Tokens.Space.s8)
            Button { dismiss() } label: {
                Image(systemName: "xmark").scaledFont(14, weight: .semibold).foregroundStyle(.secondary)
                    .frame(width: 36, height: 36).background(Circle().fill(Color.primary.opacity(0.12)))
                    // 44 pt to the finger
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Copy.phoneServersClose())
        }
        .padding(.trailing, -Tokens.Space.s4)
    }

    /// The name is the field: what is written when Return is pressed or the field is left is the session's title (an empty one is not).
    private func nameField(_ row: SessionRow) -> some View {
        let waiting = TitleRegeneration.shared.waiting.contains(key)
        return HStack(spacing: Tokens.Space.s6) {
            TextField(Copy.alertRenameTitle(), text: $name)
                .focused($editing)
                .scaledFont(21, weight: .semibold)
                .submitLabel(.done)
                .onSubmit { editing = false }
                .padding(.vertical, Tokens.Space.s14)
            Button { list.regenerateTitle(key) } label: {
                Group {
                    if waiting { ProgressView() } else { Image(systemName: "sparkles").scaledFont(18) }
                }
                .frame(width: 40, height: 40).background(Circle().fill(Color.accentColor.opacity(0.14)))
                .frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.plain).disabled(waiting)
            .accessibilityLabel(Copy.sessionMenuRegenerateTitle())
        }
        .padding(.leading, Tokens.Space.s16).padding(.trailing, Tokens.Space.s6)
        .background(Color.themeRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
        .overlay { RoundedRectangle(cornerRadius: Tokens.Radius.roomy).strokeBorder(Color.accentColor, lineWidth: editing ? 1.5 : 0) }
        .onChange(of: editing) { _, now in if now == false { save(row) } }
    }

    private func save(_ row: SessionRow) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty || title == TitleRegeneration.shared.title(of: row) { name = TitleRegeneration.shared.title(of: row) } else { list.rename(row.key, to: title) }
    }

    /// The blocks of the card, top to bottom.
    @ViewBuilder private func blocks(_ row: SessionRow) -> some View {
        if let until = row.snoozedUntil { snoozed(row, until: until) }
        places(row)
        contextBlock
        newSession(row)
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

    /// Where it runs: the server, the project and the branch.
    private func places(_ row: SessionRow) -> some View {
        let host = list.hosts.first { $0.id == row.host }
        return Grid(alignment: .leading, horizontalSpacing: Tokens.Space.s16, verticalSpacing: 0) {
            GridRow {
                label(Copy.phoneInfoServer())
                HStack(spacing: Tokens.Space.s6) {
                    Circle().fill(host?.status == .connected ? Color.green : Color.gray).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).accessibilityHidden(true)
                    Text(host?.name ?? "").lineLimit(1)
                }
            }
            .frame(minHeight: 46)
            Divider().gridCellColumns(2)
            GridRow {
                label(Copy.phoneInfoProject())
                Text(row.workspace).lineLimit(1)
            }
            .frame(minHeight: 46)
            Divider().gridCellColumns(2)
            GridRow { branchRow(row) }
        }
        .scaledFont(16)
        .padding(.horizontal, Tokens.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
    }

    private func label(_ words: String) -> some View { Text(words).foregroundStyle(.secondary).lineLimit(1) }

    @ViewBuilder private func branchRow(_ row: SessionRow) -> some View {
        label(Copy.phoneInfoBranch())
        if let branch = row.branch {
            Button {
                UIPasteboard.general.string = branch
                branchCopied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    branchCopied = false
                }
            } label: {
                HStack(spacing: Tokens.Space.s6) {
                    Text(branchCopied ? Copy.pieceCopied() : branch).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: Tokens.Space.s6)
                    Image(systemName: branchCopied ? "checkmark" : "doc.on.doc").scaledFont(13).foregroundStyle(.secondary)
                }
                .frame(minHeight: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text("–").foregroundStyle(.tertiary).frame(minHeight: 46)
        }
    }

    /// The context on the Usage page's bar: the number and its percent above it.
    private var contextBlock: some View {
        let use = contextUse(model.rows)
        return VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack {
                Text(Copy.phoneInfoContext())
                Spacer(minLength: Tokens.Space.s8)
                if let use {
                    Text(use.text()).foregroundStyle(.secondary)
                    if let share = use.share { QuotaPercent(used: share) }
                } else {
                    Text("–").foregroundStyle(.tertiary)
                }
            }
            .scaledFont(16)
            if let share = use?.share { QuotaBar(solid: share, hatched: 0) }
        }
        .padding(Tokens.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
        .accessibilityElement(children: .combine)
    }

    private func newSession(_ row: SessionRow) -> some View {
        Button { starting = NewOnBranch(host: row.host, base: row.base, branch: row.branch) } label: {
            Label(newSessionTitle(row), systemImage: row.branch == nil ? "plus" : "arrow.triangle.branch")
                .scaledFont(17).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).padding(.horizontal, Tokens.Space.s16).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Color.themeRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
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
