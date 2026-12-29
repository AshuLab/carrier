import CarrierCore
import CarrierUI
import SwiftUI

/// The bar of a chat: the session's title and under it where it runs (the server with two or more, the project and the branch of a worktree), a tap on them opens `SessionInfoSheet`, and the `…` at the right is the session's menu (`SessionMenuView`, in the chat's form).
/// Between them the capsule of the background work (`BackgroundCapsuleView`) when the chat has any: the title goes to the left and gives way as segments come, and with all four it is gone (the info card has it).
/// The list's row names the place at once; a session the list does not hold (deleted, or a provider run) says what the host said, and has no `…` and no card.
/// A new session's screen says `New session` and that it is not sent, and a tap asks where again (`repick`); once sent it says where it runs until the list holds the session.
struct ChatHeader: ViewModifier {
    /// The session on screen; nil while it is a new session's draft.
    let key: SessionKey?
    /// Set on a screen that started as a new session.
    let chat: NewChat?
    let servers: PhoneServers
    let list: SessionsList
    let model: ConversationModel?
    let repick: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openBackground) private var openBackground
    @State private var showingInfo = false
    @State private var copied = false
    /// The person chose Archive or Delete: the chat goes back to the list once the session is no longer there to read.
    @State private var leaving = false

    func body(content: Content) -> some View {
        let row = key.flatMap { list.row(for: $0) }
        let host = key?.host ?? chat?.draft?.hostId
        let server = list.hosts.count > 1 ? list.hosts.first { $0.id == host }?.name : nil
        // an unsent session's bar says only that: the card says where it runs
        let place = if row == nil, let chat { chat.sent == nil ? Copy.phoneNewSessionNotSent() : chat.place(server: server) } else { [server, row?.workspace, row?.branch].compactMap { $0 }.joined(separator: " · ") }
        // what the chat launched: its subagents and processes, and what it handed to other sessions (a run's list is the host's, read live)
        let capsule = model.map { model in
            BackgroundCapsule(
                subagents: model.subagents, processes: model.processesCard,
                handed: model.openCall == nil ? HandedOverLists(of: model.key.id, in: servers.connections.connection(for: model.key.host)?.sessions?.active ?? [], connections: servers.connections) : .empty)
        }
        let repicks = key == nil && chat?.draft != nil
        content
            .navigationTitle(row?.title ?? (chat != nil ? Copy.phoneNewSessionTitle() : model?.hostTitle ?? ""))
            // a session the list holds draws its own title and place (the tap that opens the card); the native subtitle would say the place twice
            .navigationSubtitle(row == nil && chat == nil ? place : "")
            .toolbar {
                if row != nil && (capsule?.segments.count ?? 0) < 4 || row == nil && chat != nil {
                    // with a capsule the title is left-aligned in the room the capsule leaves (the principal item takes the width it is given)
                    ToolbarItem(placement: .principal) { title(row, place: place, leading: capsule?.isVisible ?? false, repicks: repicks) }
                }
                if let model, let capsule, capsule.isVisible {
                    ToolbarItem(placement: .topBarTrailing) {
                        BackgroundCapsuleView(capsule: capsule) { openBackground(BackgroundRoute(model: model, kind: $0, levels: 1)) }
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                if let row { ToolbarItem(placement: .topBarTrailing) { menu(row) } }
            }
            .sheet(isPresented: $showingInfo) { if let key, let model { SessionInfoSheet(key: key, servers: servers, list: list, model: model).themed() } }
            // the card renames; this is for the other alerts (the confirmation of Delete)
            .sessionAlerts(list: list, renaming: .constant(nil), title: .constant(""))
            .overlay(alignment: .top) { if copied { copiedNote } }
            .smoothly(value: copied)
            .onChange(of: row?.archived == true) { _, archived in if archived, leaving { dismiss() } }
            .onChange(of: key.map { list.isGone($0) } ?? false) { _, gone in if gone, leaving { dismiss() } }
            .task { if servers.fixtureMode, servers.script.chatInfo { showingInfo = true } }
    }

    /// A button when a tap does something (the card of a session, the picker of a draft); words alone otherwise (a session just sent that the list does not hold yet).
    @ViewBuilder private func title(_ row: SessionRow?, place: String, leading: Bool, repicks: Bool) -> some View {
        let words = titleWords(row, place: place, leading: leading, repicks: repicks)
        Group {
            if row != nil || repicks {
                Button { if row != nil { showingInfo = true } else { repick() } } label: { words }
                    .buttonStyle(.plain)
                    .accessibilityHint(repicks ? Copy.phoneNewSessionChangeProject() : "")
            } else {
                words.accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: leading ? .infinity : nil, alignment: .leading)
    }

    private func titleWords(_ row: SessionRow?, place: String, leading: Bool, repicks: Bool) -> some View {
        VStack(alignment: leading ? .leading : .center, spacing: 0) {
            HStack(spacing: Tokens.Space.s4) {
                RollingTitle(
                    text: row.map { TitleRegeneration.shared.title(of: $0) } ?? Copy.phoneNewSessionTitle(),
                    waiting: key.map { TitleRegeneration.shared.waiting.contains($0) } ?? false
                )
                .scaledFont(17, weight: .semibold)
                if repicks { Glyph(.chevronDown, size: 10).foregroundStyle(.secondary).accessibilityHidden(true) }
            }
            if place.isEmpty == false { Text(place).scaledFont(12).foregroundStyle(.secondary).lineLimit(1) }
        }
    }

    private func menu(_ row: SessionRow) -> some View {
        Menu {
            SessionMenuView(row: row, list: list, inChat: true, copied: showCopied, leaving: { leaving = true }, rename: {})
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Copy.phoneChatMenu())
    }

    private var copiedNote: some View {
        Label(Copy.pieceCopied(), systemImage: "checkmark")
            .scaledFont(14, weight: .medium)
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
            .glassSurface(.regular, flat: Color.themeRaised, in: Capsule())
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
