import CarrierCore
import CarrierUI
import SwiftUI

/// The bar of a chat: the session's title and under it where it runs (the server with two or more, the project and the branch of a worktree), a tap on them opens `SessionInfoSheet`, and the `…` at the right is the session's menu (`SessionMenuView`, in the chat's form).
/// Between them the capsule of the background work (`BackgroundCapsuleView`) when the chat has any: the title goes to the left and gives way as segments come, and with all four it is gone (the info card has it).
/// The list's row names the place at once; a session the list does not hold (deleted, or a provider run) says what the host said, and has no `…` and no card.
struct ChatHeader: ViewModifier {
    let key: SessionKey
    let servers: PhoneServers
    let list: SessionsList
    let model: ConversationModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openBackground) private var openBackground
    @State private var showingInfo = false
    @State private var renaming: SessionRow?
    @State private var newTitle = ""
    @State private var starting: NewOnBranch?
    @State private var copied = false
    /// The person chose Archive or Delete: the chat goes back to the list once the session is no longer there to read.
    @State private var leaving = false

    /// Where "New session on <branch>" starts: the session's project, and its branch when it works in a worktree.
    struct NewOnBranch: Identifiable {
        let id = UUID()
        let host: String
        let base: String
        let branch: String?
    }

    func body(content: Content) -> some View {
        let row = list.rows.first { $0.key == key }
        let place = [list.hosts.count > 1 ? list.hosts.first { $0.id == key.host }?.name : nil, row?.workspace, row?.branch].compactMap { $0 }.joined(separator: " · ")
        // what the chat launched: its subagents and processes, and what it handed to other sessions (a run's list is the host's, read live)
        let capsule = BackgroundCapsule(
            subagents: model.subagents, processes: model.processesCard,
            handed: model.openedSubagent == nil ? HandedOverLists(of: key.id, in: servers.connections.connection(for: key.host)?.sessions?.active ?? []) : .empty)
        content
            .navigationTitle(row?.title ?? model.hostTitle ?? "")
            // a session the list holds draws its own title and place (the tap that opens the card); the native subtitle would say the place twice
            .navigationSubtitle(row == nil ? place : "")
            .toolbar {
                if let row, capsule.segments.count < 4 {
                    // with a capsule the title is left-aligned in the room the capsule leaves (the principal item takes the width it is given)
                    ToolbarItem(placement: .principal) { title(row, place: place, leading: capsule.isVisible) }
                }
                if capsule.isVisible {
                    ToolbarItem(placement: .topBarTrailing) {
                        BackgroundCapsuleView(capsule: capsule) { openBackground(BackgroundRoute(model: model, kind: $0, levels: 1)) }
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                if let row { ToolbarItem(placement: .topBarTrailing) { menu(row) } }
            }
            .sheet(isPresented: $showingInfo) { SessionInfoSheet(key: key, list: list, model: model).themed() }
            .sheet(item: $starting) { NewSessionFlow(servers: servers, starting: ($0.host, $0.base, $0.branch)).themed() }
            .sessionAlerts(list: list, renaming: $renaming, title: $newTitle)
            .overlay(alignment: .top) { if copied { copiedNote } }
            .smoothly(value: copied)
            .onChange(of: row?.archived == true) { _, archived in if archived, leaving { dismiss() } }
            .onChange(of: list.isGone(key)) { _, gone in if gone, leaving { dismiss() } }
            .task { if servers.fixtureMode, servers.script.chatInfo { showingInfo = true } }
    }

    private func title(_ row: SessionRow, place: String, leading: Bool) -> some View {
        Button { showingInfo = true } label: {
            VStack(alignment: leading ? .leading : .center, spacing: 0) {
                RollingTitle(text: TitleRegeneration.shared.title(of: row), waiting: TitleRegeneration.shared.waiting.contains(key)).scaledFont(17, weight: .semibold)
                if place.isEmpty == false { Text(place).scaledFont(12).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: leading ? .infinity : nil, alignment: .leading)
    }

    private func menu(_ row: SessionRow) -> some View {
        Menu {
            SessionMenuView(
                row: row, list: list, inChat: true, copied: showCopied,
                newSession: { starting = NewOnBranch(host: row.host, base: row.base, branch: row.branch) }, leaving: { leaving = true }
            ) {
                newTitle = row.titled ? row.title : ""
                renaming = row
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Copy.phoneChatMenu())
    }

    private var copiedNote: some View {
        Label(Copy.pieceCopied(), systemImage: "checkmark")
            .scaledFont(14, weight: .medium)
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
            .glassSurface(.regular, flat: Color(.secondarySystemBackground), in: Capsule())
            .padding(.top, Tokens.Space.s8)
            .moving(.opacity)
    }

    private func showCopied() {
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
