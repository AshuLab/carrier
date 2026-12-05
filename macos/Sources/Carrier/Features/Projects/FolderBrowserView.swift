import CarrierCore
import CarrierUI
import SwiftUI

/// The folder browser of the shared sheet (docs/specs/projects.md, "Open a folder"): the folders of the server's disk, not this Mac's, drawn as the rest of the sheet is. It is another
/// mode of the sheet, like New project…, and Back returns to what it replaced. Single click chooses a folder, double click, Return and → open it, ← and ⌘↑ go up, ↑ and ↓ move, Escape
/// cancels; Use this folder (⌘Return) hands the chosen path to the sheet, which does with it what a folder panel's answer did.
struct FolderBrowserView: View {
    @Environment(\.pieceTheme) private var theme
    let model: FolderBrowserModel
    let purpose: FolderBrowserPurpose
    /// The server's name, in the title.
    let hostName: String
    /// Whether the server is this Mac: a remote one says whose disk this is.
    let hostIsHere: Bool
    /// What `~` means on the server, for the crumbs and the chosen path.
    let home: String
    /// The server's Carrier folder, which a folder to put a clone or a project in cannot be inside.
    let carrierFolder: String
    let choose: (String) -> Void
    let back: () -> Void
    let cancel: () -> Void
    @FocusState private var focused: Bool

    private var loading: Bool {
        if case .loading = model.phase { true } else { false }
    }

    /// The path Use this folder would choose; nil until a folder was listed.
    private var chosen: String? { model.state?.chosenPath }

    private var refusal: String? { chosen.flatMap { purpose.refusal(of: $0, carrierFolder: carrierFolder) } }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            VStack(alignment: .leading, spacing: Tokens.Space.s12) {
                header
                crumbsRow
            }
            .padding(.horizontal, Tokens.Space.s24)
            .padding(.top, Tokens.Space.s22)
            .padding(.bottom, Tokens.Space.s12)

            SettingsDivider()
            content
            if let refusal { ProblemLine(text: refusal, announces: false).padding(.horizontal, Tokens.Space.s24).padding(.bottom, Tokens.Space.s8) }
            SettingsDivider()
            footer
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat]) { press in answer(press) }
        .onAppear { focused = true }
        .task { model.start() }
    }

    // MARK: Header & crumbs

    private var header: some View {
        HStack(spacing: Tokens.Space.s12) {
            Glyph(.folderPlus, size: 16).foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(.tint.opacity(0.16)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(Copy.projectsBrowseTitle(host: hostName)).scaledFont(16, weight: .semibold).lineLimit(1)
                Text(hostIsHere ? purpose.message() : Copy.projectsBrowseSubtitleRemote(message: purpose.message(), host: hostName))
                    .scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private var crumbsRow: some View {
        let crumbs = model.state.flatMap { model.phase == .ready ? $0.crumbs : nil } ?? folderCrumbs(of: model.path, home: home)
        return HStack(alignment: .top, spacing: Tokens.Space.s8) {
            FlowLayout(spacing: Tokens.Space.s2) {
                ForEach(Array(crumbs.enumerated()), id: \.element.id) { index, crumb in
                    HStack(spacing: Tokens.Space.s2) {
                        if index > 0 { Glyph(.chevronRight, size: 8).foregroundStyle(.tertiary).accessibilityHidden(true) }
                        crumbView(crumb)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Tokens.Space.s2) {
                ForEach(model.state?.shortcuts() ?? []) { shortcut in
                    Button { model.go(to: shortcut.path) } label: {
                        Label(shortcut.title, icon: shortcut.kind == .home ? .home : .folder).labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(HoverTextButtonStyle(tint: nil))
                    .disabled(shortcut.isCurrent)
                }
                IconButton(icon: .arrowUp, name: Copy.projectsBrowseUp(), enabled: model.state?.parentPath != nil, shortcut: "⌘↑") { model.goUp() }
                let showing = model.state?.showHidden == true
                IconButton(icon: showing ? .eye : .eyeOff, name: showing ? Copy.projectsBrowseHideHidden() : Copy.projectsBrowseShowHidden(), enabled: model.state != nil, pressed: showing) {
                    model.toggleHidden()
                }
            }
            .fixedSize()
        }
    }

    @ViewBuilder private func crumbView(_ crumb: FolderCrumb) -> some View {
        let label = Text(crumb.title).scaledFont(12, weight: crumb.isCurrent ? .semibold : .regular).lineLimit(1)
        if crumb.isCurrent {
            label.foregroundStyle(.primary).padding(.horizontal, Tokens.Space.s4)
                .accessibilityLabel(spokenTitle(of: crumb)).accessibilityAddTraits(.isSelected)
        } else {
            Button { model.go(to: crumb.path) } label: { label.padding(.horizontal, Tokens.Space.s4).padding(.vertical, Tokens.Space.s2).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel(spokenTitle(of: crumb))
        }
    }

    /// What VoiceOver says for a crumb: `~` and `/` are not words.
    private func spokenTitle(of crumb: FolderCrumb) -> String {
        switch crumb.kind {
        case .home: Copy.projectsBrowseHome()
        case .root: Copy.projectsBrowseRoot()
        case .folder: crumb.title
        }
    }

    // MARK: The folders

    @ViewBuilder private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    switch model.phase {
                    case .failed(_, let words):
                        HStack(spacing: Tokens.Space.s10) {
                            ProblemLine(text: words)
                            Spacer(minLength: 8)
                            Button(Copy.projectsBrowseTryAgain()) { model.retry() }.buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
                        }
                        .padding(Tokens.Space.s12).frame(maxWidth: .infinity, alignment: .leading).settingsCard()
                    case .loading where model.state == nil:
                        HStack(spacing: Tokens.Space.s8) {
                            ProgressView().controlSize(.small)
                            Text(Copy.projectsBrowseLoading()).scaledFont(12).foregroundStyle(.secondary)
                        }
                        .padding(Tokens.Space.s12).frame(maxWidth: .infinity, alignment: .leading).settingsCard()
                        .accessibilityElement(children: .combine)
                    default:
                        if let state = model.state { folders(state) }
                    }
                }
                .padding(.horizontal, Tokens.Space.s16)
                .padding(.vertical, Tokens.Space.s14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: model.state?.highlighted) { _, path in
                if let path { proxy.scrollTo(path) }
            }
        }
    }

    @ViewBuilder private func folders(_ state: FolderBrowserState) -> some View {
        if let empty = state.emptyLine() {
            Text(empty).scaledFont(12).foregroundStyle(.secondary).padding(Tokens.Space.s12).frame(maxWidth: .infinity, alignment: .leading).settingsCard()
        } else {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                ForEach(Array(state.entries.enumerated()), id: \.element.id) { index, entry in
                    VStack(spacing: Tokens.Space.none) {
                        if index > 0 { SettingsDivider() }
                        DirectoryRow(entry: entry, highlighted: state.highlighted == entry.path, fill: theme.accent.opacity(0.16), select: { model.select(entry.path) }, open: { model.go(to: entry.path) })
                    }
                    .id(entry.path)
                }
            }
            .padding(Tokens.Space.s4)
            .settingsCard()
            // what was asked for next is drawn over the folder that is still shown, which cannot be pressed meanwhile
            .opacity(loading ? 0.5 : 1)
            .allowsHitTesting(loading == false)
        }
        if let note = state.truncatedNote() {
            Text(note).scaledFont(11).foregroundStyle(.tertiary).padding(.horizontal, Tokens.Space.s10)
        }
    }

    // MARK: Footer & keys

    private var footer: some View {
        HStack(spacing: Tokens.Space.s12) {
            Button(Copy.projectsBack(), action: back).buttonStyle(SecondaryCapsuleButtonStyle())
            Spacer(minLength: 8)
            if let chosen {
                Text(abbreviatedSheetPath(chosen, home: home))
                    .scaledFont(11, design: .monospaced).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .tooltip(chosen)
                    .accessibilityLabel(Copy.projectsBrowseChosen() + ": " + chosen)
            }
            Button(Copy.projectsCancel(), action: cancel).buttonStyle(SecondaryCapsuleButtonStyle()).keyboardShortcut(.cancelAction)
            Button(purpose.primaryTitle()) { if let chosen { choose(chosen) } }
                .buttonStyle(PrimaryCapsuleButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(chosen == nil || model.phase != .ready || refusal != nil)
        }
        .padding(.horizontal, Tokens.Space.s20)
        .padding(.vertical, Tokens.Space.s12)
    }

    private func answer(_ press: KeyPress) -> KeyPress.Result {
        let command = press.modifiers.contains(.command)
        let key: FolderBrowserKey
        switch press.key {
        case .upArrow: key = command ? .parent : .up
        case .downArrow: key = .down
        case .leftArrow: key = .left
        case .rightArrow: key = .enter
        case .return where command == false: key = .enter
        case .escape: key = .escape
        default: return .ignored
        }
        if model.press(key) == .cancel { cancel() }
        return .handled
    }
}

/// A folder of the listing: its glyph and name, a git chip when it is a repository, and a chevron that opens it. Hidden folders are quieter.
private struct DirectoryRow: View {
    let entry: DirectoryEntry
    let highlighted: Bool
    let fill: Color
    let select: () -> Void
    let open: () -> Void

    var body: some View {
        HoverRow(action: select, fill: highlighted ? fill : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                Glyph(.folder, size: 15).foregroundStyle(entry.hidden ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                Text(entry.name).scaledFont(13, weight: .medium).foregroundStyle(entry.hidden ? .secondary : .primary).lineLimit(1).truncationMode(.middle)
                if entry.git { StatusChip(text: Copy.projectsBrowseGit(), tint: .secondary) }
                Spacer(minLength: 8)
            }
            .padding(.leading, Tokens.Space.s10).padding(.trailing, Tokens.Space.s40).padding(.vertical, Tokens.Space.s8)
        }
        // a double click opens it; the button of the row only chooses
        .simultaneousGesture(TapGesture(count: 2).onEnded(open))
        .overlay(alignment: .trailing) {
            Button(action: open) { CardChevron(open: false, width: 16).frame(width: 40, height: 32).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
        }
        .accessibilityLabel(entry.git ? entry.name + ", " + Copy.projectsBrowseGitLabel() : entry.name)
        .accessibilityAddTraits(highlighted ? .isSelected : [])
        .accessibilityAction(named: Copy.projectsBrowseOpen(name: entry.name), open)
    }
}
