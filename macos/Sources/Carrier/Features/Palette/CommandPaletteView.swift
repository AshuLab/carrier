import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The command palette ([palette](../../../../../docs/macos/palette.md)): a box over the window with a field and the list under it, over a dimmed
/// window. It draws `paletteRows` and runs the row picked; ⌘P is the window's and closes it as esc does.
struct CommandPaletteView: View {
    let shell: WindowShell
    /// What the sidebar lists now, read where the list is drawn so the rows follow a session or a terminal that opens, closes or is renamed.
    let sessions: () -> [SessionRow]
    let terminals: () -> [TerminalSidebarSection]
    /// The terminal pane that had the keyboard when the palette opened, which `close` gives it back to.
    let pane: UUID?
    let close: () -> Void
    @State private var query = ""
    @State private var selected = 0
    /// The steps a row opened, the last one on screen; esc goes back one before it closes.
    @State private var steps: [PaletteStep] = []
    /// Why the first message was not sent, in the draft's words, and whether it is being sent: the text stays either way.
    @State private var notSent: String?
    @State private var starting = false
    @State private var startTask: Task<Void, Never>?
    @AppStorage(Preference.paletteLastTerminalGroup) private var lastTerminalGroup
    @FocusState private var focused: Bool

    private var rows: [PaletteRow] {
        if let step = steps.last { return step.rows(query, input: input) }
        return emptyGroups.isEmpty ? paletteRows(query, input: input) : emptyGroups.flatMap(\.rows)
    }

    /// With the box empty on the first list: what was used last, then the suggestions. Empty once something is typed or a step is open.
    private var emptyGroups: [PaletteGroup] {
        guard steps.isEmpty, query.contains(where: { $0.isWhitespace == false }) == false else { return [] }
        return paletteEmptyGroups(input: input, history: .stored())
    }

    private var input: PaletteInput {
        let listed = sessions()
        var input = PaletteInput(selection: shell.selection, sessions: listed, terminals: terminals())
        input.carrier = PaletteApp.carrier
        input.projects = paletteProjects(listed)
        input.lastTerminalGroup = UUID(uuidString: lastTerminalGroup)
        input.sessionDefaults = SessionsDefaultsStore.shared.byHost
        return input
    }

    /// The footer: the step's own line, and on the first list one that says → browses while the row picked is Sessions or Terminal, or ⌘↵ starts a session while it is a project.
    private var footer: String {
        if let step = steps.last { return step.hint }
        guard rows.indices.contains(selected) else { return Copy.paletteCloseHint() }
        if rows[selected].browse != nil { return Copy.paletteBrowseHint() }
        return rows[selected].create != nil ? Copy.paletteCreateHint() : Copy.paletteCloseHint()
    }

    private var context: PaletteContext {
        PaletteContext(
            shell: shell, showSettings: { WindowController.shared.showSettings($0, place: $1) }, perform: { WindowController.shared.perform($0) },
            terminal: { TerminalMenuControls.shared.run($0, pane: pane) }, app: { PaletteApp.run($0) }, systemIsDark: PaletteApp.systemIsDark,
            newTerminal: { group in
                if let group { lastTerminalGroup = group.uuidString }
                WindowController.shared.openNewTerminal(group: group)
            },
            startNewSession: { WindowController.shared.startNewSession(in: $0, host: $1, branch: nil) },
            startSession: { await WindowController.shared.startSession(in: $0, host: $1, text: $2) })
    }

    /// A row with a step opens it and the box stays. Any other closes the box first, so the keyboard is back where it was before the row goes to its place,
    /// which takes the focus if it has a use for it. A Terminal menu action is given the pane the keyboard went back to, as that pane's own focus settles later.
    private func pick(_ row: PaletteRow) {
        record(row)
        if let next = row.step { return open(next) }
        close()
        row.run(context)
    }

    /// What was picked in the first list goes into the recent ones; the choices inside a step do not.
    private func record(_ row: PaletteRow) {
        guard steps.isEmpty else { return }
        var history = PaletteHistory.stored()
        history.record(row.id)
        history.store()
    }

    private func open(_ next: PaletteStep) {
        steps.append(next)
        query = ""
        selected = 0
    }

    /// ⌘↵ on a project row of the first list goes to the first message of a new session there; Return on it still opens its page.
    private func create() -> KeyPress.Result {
        guard steps.isEmpty, rows.indices.contains(selected), let next = rows[selected].create else { return .ignored }
        record(rows[selected])
        open(next)
        return .handled
    }

    /// → on a row that browses opens its list while the field is empty or the caret is at its end; ← on an empty field leaves the browse list
    /// (the field keeps its caret keys otherwise).
    private func browse() -> KeyPress.Result {
        let editor = NSApp.keyWindow?.firstResponder as? NSTextView
        guard steps.isEmpty, rows.indices.contains(selected), let next = rows[selected].browse,
              rightArrowBrowses(query: query, selection: editor?.selectedRange()) else { return .ignored }
        open(next)
        return .handled
    }

    private func leaveBrowse() -> KeyPress.Result {
        guard steps.leftArrowGoesBack(query: query) else { return .ignored }
        back()
        return .handled
    }

    private func back() {
        guard starting == false else { return }
        guard steps.goBack() else { return close() }
        notSent = nil
        query = ""
        selected = 0
    }

    /// Return in the first message: with no text the draft opens with the project chosen; with text the session starts, and when it cannot the reason shows and the text stays.
    private func submit() {
        guard case .message(let message)? = steps.last?.content else {
            if rows.indices.contains(selected) { pick(rows[selected]) }
            return
        }
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return openDraft(message) }
        guard starting == false else { return }
        starting = true
        notSent = nil
        let text = query
        startTask = Task {
            let result = await message.send(context, text)
            starting = false
            // closed meanwhile (the dimmed window, ⌘P): the palette is gone, or a new one is open that this start knows nothing of
            guard Task.isCancelled == false else { return }
            switch result {
            case .started(let key):
                close()
                // the key is built from the host the start used
                shell.selection = .session(key)
            case .refused(let reason): notSent = reason
            }
        }
    }

    private func openDraft(_ message: PaletteMessage) {
        guard starting == false else { return }
        close()
        message.openDraft(context)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        selected = min(max(selected + step, 0), max(rows.count - 1, 0))
        return .handled
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Space.none) {
                TextField(steps.last?.field ?? Copy.paletteField(), text: $query)
                    .settingsField(icon: .search, focused: $focused)
                    .scaledFont(15)
                    .padding(Tokens.Space.s12)
                    .onSubmit(submit)
                SettingsDivider()
                list
                SettingsDivider()
                Text(footer)
                    .scaledFont(11.5)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Space.s16)
                    .padding(.vertical, Tokens.Space.s8)
            }
            .frame(width: 640)
            .glassSurface(material: .regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
            .offset(y: 92)
            .onKeyPress(.escape) {
                back()
                return .handled
            }
            .onKeyPress(keys: [.return]) { press in
                guard press.modifiers.contains(.command) else { return .ignored }
                guard case .message(let message)? = steps.last?.content else { return create() }
                openDraft(message)
                return .handled
            }
            .onKeyPress(.rightArrow) { browse() }
            .onKeyPress(.leftArrow) { leaveBrowse() }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            // the field is the box's only stop: Tab and ⇧Tab (which arrives as the back-tab character) would take the keyboard to the window behind it, where esc does not close the box
            .onKeyPress(keys: [.tab, KeyEquivalent("\u{19}")]) { _ in .handled }
            .onChange(of: query) {
                selected = 0
                notSent = nil
            }
            // the focus stays in the field, so a refusal is said aloud here
            .onChange(of: notSent) { _, reason in
                if let reason { AccessibilityNotification.Announcement(reason).post() }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Copy.shortcutPalette())
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { focused = true }
        .onDisappear { startTask?.cancel() }
        // what each host says a new session opens with, for the plan a project's row shows
        .task {
            await withTaskGroup(of: Void.self) { group in
                for connection in HostConnections.shared.shown where connection.reach.answers {
                    group.addTask { await SessionsDefaultsStore.shared.refresh(host: connection.id, client: connection.client) }
                }
            }
        }
    }

    @ViewBuilder private var list: some View {
        let rows = rows
        let titles = Dictionary(emptyGroups.compactMap { group in group.rows.first.map { ($0.id, group.title) } }, uniquingKeysWith: { first, _ in first })
        if case .message(let message)? = steps.last?.content {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? message.title : message.titleWithText).scaledFont(12, weight: .semibold).foregroundStyle(.secondary)
                CardFactsGrid(facts: message.plan.map { CardFactsGrid<EmptyView>.Fact(label: $0.label, value: $0.value, detail: $0.detail) }).scaledFont(13)
                Text(starting ? message.starting : message.note).scaledFont(11.5).foregroundStyle(.secondary)
                if let notSent { ProblemNotice(sentences: notSent) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Space.s16)
        } else if rows.isEmpty {
            let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            Text(typed.isEmpty ? Copy.paletteEmptyList() : Copy.paletteNoMatch(query: typed))
                .scaledFont(13)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Tokens.Space.none) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if let group = row.group, group != rows[..<index].last?.group {
                                Text(group)
                                    .scaledFont(11.5, weight: .semibold)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, Tokens.Space.s10)
                                    .padding(.top, index == 0 ? Tokens.Space.s4 : Tokens.Space.s10)
                                    .padding(.bottom, Tokens.Space.s2)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            if let title = titles[row.id] { PaletteGroupTitle(title: title) }
                            PaletteRowView(row: row, selected: index == selected) { pick(row) }.id(row.id)
                        }
                    }
                    .padding(Tokens.Space.s6)
                }
                .frame(maxHeight: 340)
                .onChange(of: selected) { if rows.indices.contains(selected) { proxy.scrollTo(rows[selected].id) } }
            }
        }
    }
}

/// The title of a group of the empty box, over its first row.
private struct PaletteGroupTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .scaledFont(11.5, weight: .semibold)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.top, Tokens.Space.s8)
            .padding(.bottom, Tokens.Space.s4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One line of the list: its icon, its name (and under it its detail), its kind and its key at the right.
private struct PaletteRowView: View {
    let row: PaletteRow
    let selected: Bool
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HoverRow(action: action, fill: selected ? theme.accent.opacity(0.18) : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                Glyph(row.icon, size: 15).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    HStack(spacing: Tokens.Space.s10) {
                        Text(row.title).scaledFont(13.5).lineLimit(1)
                        if let subtitle = row.subtitle {
                            Text(subtitle).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                        }
                    }
                    if let detail = row.detail { Text(detail).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: Tokens.Space.s12)
                if let kind = row.kind { Text(kind).scaledFont(11.5).foregroundStyle(.secondary) }
                if let key = row.key { Text(key).scaledFont(12, weight: .semibold, design: .monospaced).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s8)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension CommandPaletteView {
    /// The projects of every host the app reads, This Mac's first, each with the sessions of its own host; the host's name is said only when there are several.
    @MainActor fileprivate func paletteProjects(_ sessions: [SessionRow]) -> [PaletteProject] {
        let hosts = HostConnections.shared.showing(ServerRegistry.shared.choices)
        let projects = ProjectsHostsModel.shared
        return hosts.flatMap { choice in
            projects.rows(ofHost: choice.id).map { PaletteProject($0, host: choice.id, hostName: hosts.count > 1 ? choice.displayName() : nil, sessions: sessions) }
        }
    }
}
