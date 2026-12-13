import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// What a project's page opens with: the notice when its host or its folder is the problem, and the header (the icon, the name, where it is and its tags).

extension ProjectDetailView {
    /// What is wrong before anything else: the host does not answer (its last answer shows, dimmed), or the folder is not on it any more; and, for a project of another host, that the page only shows it.
    @ViewBuilder var banner: some View {
        if host.isDown {
            NoticeCard(symbol: .cloudOff, tint: .red, title: Copy.projectsDetailHostDown(host: host.server.title)) {
                Button(Copy.projectsDetailViewHost(), action: host.view).buttonStyle(CarrierButtonStyle(.tinted))
            }
        } else if row.status != .ready {
            NoticeCard(symbol: .warning, tint: .orange, title: Copy.projectsDetailFolderGone(host: host.server.title)) {
                if writes.canChange { Button(Copy.projectsLocate(), action: locate).buttonStyle(CarrierButtonStyle(.tinted)) }
            }
        }
        if let reason = writes.reason(), host.isDown == false { NoticeCard(symbol: .lock, tint: .gray, title: reason) {} }
    }

    /// The header is not a card: the project's icon (a click changes it), its name as a field, the host it is on with its repository, and its tags.
    var header: some View {
        SettingsGroup(title: "", card: false) {
            HStack(alignment: .center, spacing: Tokens.Space.s16) {
                iconButton
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    ProjectNameField(stored: row.customName ?? "", prompt: row.folderName) { await model.setName($0, path: row.path) }
                        .disabled(writes.canChange == false).help(writes.reason() ?? "")
                    meta
                    tags
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .opacity(host.isDown ? 0.55 : 1).allowsHitTesting(host.isDown == false)
        }
    }

    /// The project's icon at the page's size; under the pointer it says Change, and a click opens the colours, marks and the image chooser.
    private var iconButton: some View {
        Button { pickingIcon = true } label: {
            ProjectIcon(tile: row.tile, images: model.iconImages, side: ProjectIcon.heroSize)
                .overlay {
                    let shape = RoundedRectangle(cornerRadius: ProjectIcon.radius * (ProjectIcon.heroSize / ProjectIcon.size), style: .continuous)
                    shape.fill(Color.black.opacity(0.55)).overlay { Text(Copy.projectsChange()).scaledFont(12, weight: .semibold).foregroundStyle(.white) }
                        .opacity(pointerOnIcon && writes.canChange ? 1 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(writes.canChange == false).help(writes.reason() ?? "")
        .onPointerOver { pointerOnIcon = $0 }
        .animation(.easeOut(duration: 0.12), value: pointerOnIcon)
        .accessibilityLabel(Copy.projectsChangeIcon())
        .accessibilityValue(iconSummary)
        .popover(isPresented: $pickingIcon, arrowEdge: .bottom) {
            ProjectIconPopover(
                selectedColor: row.iconColor,
                selectedMark: row.iconMark,
                hasImage: row.iconImage != nil,
                setColor: { color in Task { await model.setIconColor(color, path: row.path) } },
                setMark: { mark in Task { await model.setIconMark(mark, path: row.path) } },
                chooseImage: chooseImage,
                reset: { Task { await model.resetIcon(path: row.path) } }
            )
            .padding(Tokens.Space.s14)
        }
    }

    /// The host the project is on (its icon, its state dot and its name) and, when it has one, its repository.
    private var meta: some View {
        HStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(host.server.tone.color).frame(width: 7, height: 7).accessibilityHidden(true)
                hostIconImage(host.server.icon, side: 13, theme: theme).foregroundStyle(.primary)
                Text(host.server.title).foregroundStyle(.primary)
            }
            if let repo = row.repo {
                Text(verbatim: "·").foregroundStyle(.tertiary)
                Text(repo).scaledFont(11.5, design: .monospaced).lineLimit(1).truncationMode(.middle)
            }
        }
        .scaledFont(12.5).foregroundStyle(.secondary)
    }

    /// The tags as chips that can be removed, and a field that adds one on Return.
    private var tags: some View {
        FlowLayout(spacing: Tokens.Space.s6) {
            ForEach(row.tags, id: \.self) { tag in
                ProjectTagChip(tag: tag, remove: writes.canChange ? { Task { await model.removeTag(tag, path: row.path) } } : nil)
            }
            if writes.canChange {
                TextField("", text: $newTag, prompt: Text(Copy.projectsAddTag()))
                    .scaledFont(12)
                    .settingsField(width: 130, icon: .plus)
                    .autocorrectionDisabled()
                    .onSubmit(addTag)
                    .accessibilityLabel(Copy.projectsAddTag())
            }
        }
    }
}
