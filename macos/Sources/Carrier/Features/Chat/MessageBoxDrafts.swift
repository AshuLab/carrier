import CarrierCore
import CarrierUI
import SwiftUI

extension EnvironmentValues {
    /// The title of the session whose box this is, which a draft saved from it says it comes from.
    @Entry var promptDraftOrigin = ""
}

/// What the box does with drafts: puts what it holds aside, or takes one back (and what it held becomes a draft, so nothing is lost).
extension MessageBox {
    var content: BoxContent { BoxContent(text: text, files: attachments, references: picked?.wrappedValue ?? []) }

    /// A dictation that listens, or whose text is still to come, would write into the box after it was saved: as Enter does, the press only ends it.
    private func endsDictation() -> Bool {
        guard sendAllowed == false else { return false }
        dictation.stop(ownedBy: dictationOwner)
        return true
    }

    /// Saves what the box holds as a draft; when a file of it cannot be kept, the box stays as it is, the chip says why and the Mac beeps. What it held is let go of: the host's copies of its files are taken away.
    private func putAside() -> Bool {
        guard PromptDrafts.standard.save(content, origin: draftOrigin) else {
            NSSound.beep()
            return false
        }
        for file in attachments { uploads.remove(file) }
        return true
    }

    func saveDraft() {
        if endsDictation() { return }
        endWalk()
        if putAside() { fill(BoxContent()) }
    }

    func useDraft(_ id: PromptDraft.ID) {
        if endsDictation() { return }
        endWalk()
        // what the box holds is put aside first; when it cannot be, the draft stays in the list and the box as it is
        if content.isEmpty == false, putAside() == false { return }
        guard let taken = PromptDrafts.standard.take(id) else { return }
        fill(taken.content, release: taken.release)
    }

    /// The text goes into the box and the files are uploaded to the host of this box's session, from where they are on this Mac; the drafts' own copies go once that is done.
    private func fill(_ content: BoxContent, release: (@Sendable () -> Void)? = nil) {
        if content.files.isEmpty == false { withAnimation(.smooth(duration: 0.2)) { _ = uploads.attach(content.files.map { URL(fileURLWithPath: $0.path) }, cleanup: release) } }
        // a draft is of no host: its tags of sessions stay only where this host lists the session
        let known = Set(catalog.sessions.map(\.id))
        picked?.wrappedValue = content.references.filter { $0.sessionId.map(known.contains) ?? true }
        text = content.text
        cursor = content.text.utf16.count
        focus.wrappedValue = true
    }
}

/// The one button of the drafts in the message box's row. With a message in the box it saves it; with the box empty it opens the drafts to
/// bring one back. A small badge says how many there are.
struct PromptDraftButton: View {
    @Environment(\.pieceTheme) private var theme
    let holdsMessage: Bool
    let save: () -> Void
    let use: (PromptDraft.ID) -> Void
    private let drafts = PromptDrafts.standard
    @State private var open = false

    var body: some View {
        let count = drafts.all.count
        let opens = holdsMessage == false && count > 0
        IconButton(
            icon: .inbox, name: opens ? Copy.chatDraftsTitle() : Copy.chatDraftSave(), enabled: holdsMessage || count > 0,
            shortcut: "⌘S", pressed: open, size: .large, action: { if opens { open.toggle() } else { save() } }
        )
        .keyboardShortcut("s", modifiers: .command)
        .accessibilityValue(count > 0 ? "\(count)" : "")
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                Text("\(count)").scaledFont(9, weight: .semibold).monospacedDigit()
                    .padding(.horizontal, Tokens.Space.s3).frame(minWidth: 14, minHeight: 14)
                    // faint accent over an opaque base, so the badge covers the icon instead of letting it show through
                    .background(Capsule().fill(theme.accent.opacity(0.45)))
                    .background(Capsule().fill(.background))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .popover(isPresented: $open, arrowEdge: .top) {
            PromptDraftList(drafts: drafts.all, use: { id in
                open = false
                use(id)
            }, delete: drafts.delete)
        }
        // the last one was deleted from the list: nothing left to show
        .onChange(of: count) { if count == 0 { open = false } }
    }
}

private struct PromptDraftList: View {
    let drafts: [PromptDraft]
    let use: (PromptDraft.ID) -> Void
    let delete: (PromptDraft.ID) -> Void
    /// How tall the rows are, so the popover is as tall as they need and scrolls past that.
    @State private var height: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(Copy.chatDraftsTitle()).scaledFont(11, weight: .semibold).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s8)
            ScrollView {
                VStack(spacing: Tokens.Space.none) {
                    ForEach(drafts) { draft in PromptDraftRow(draft: draft, use: { use(draft.id) }, delete: { delete(draft.id) }) }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .frame(height: min(height, 320))
        }
        .padding(Tokens.Space.s8).frame(width: 360)
    }
}

private struct PromptDraftRow: View {
    let draft: PromptDraft
    let use: () -> Void
    let delete: () -> Void
    @State private var hovering = false

    private var detail: String {
        let age = agoText(Int(draft.saved.timeIntervalSince1970 * 1000), now: Int(Date().timeIntervalSince1970 * 1000))
        return draft.origin.isEmpty ? age : "\(draft.origin) · \(age)"
    }

    var body: some View {
        HStack(spacing: Tokens.Space.s5) {
            HoverRow(action: use) { _ in
                VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                    Text(draft.preview).scaledFont(13).lineLimit(1)
                    HStack(spacing: Tokens.Space.s5) {
                        ForEach(draft.files.prefix(4), id: \.path) { DraftFileMark(path: $0.path) }
                        Text(detail).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s6)
            }
            // the bin is drawn on hover only: VoiceOver reaches it here
            .accessibilityAction(named: Copy.chatDraftDelete(), delete)
            IconButton(icon: .trash, name: Copy.chatDraftDelete(), action: delete).opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0 }
    }
}

/// A draft's file in its row: the picture itself for an image, the file glyph for the rest.
private struct DraftFileMark: View {
    let path: String
    @State private var thumbnail: NSImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFill()
            } else {
                Glyph(.file, size: 12).foregroundStyle(.secondary)
            }
        }
        .frame(width: 18, height: 18)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.small))
        .accessibilityHidden(true)
        .task(id: path) {
            thumbnail = await AttachmentChip.thumbnail(of: AttachedFile(path: path, kind: attachmentKind(ofExtension: (path as NSString).pathExtension)))
        }
    }
}
