import CarrierCore
import CarrierUI
import SwiftUI

/// Where the session works, a sheet over the empty chat from its card: the New worktree switch with the worktree's branch, and the branch it starts from (or the folder's, which is switched when the message
/// is sent), with the search floating at the foot. The rules, the warnings (not pushed, behind origin, uncommitted files) and the lists are the Mac's (`NewSessionModel`); choosing changes the draft at once,
/// and picking a branch closes the sheet.
struct BranchSheet: View {
    @Bindable var model: NewSessionModel
    /// The project and the server, under the title.
    let place: String
    @State private var query = ""
    /// The folder's own tab: it opens on the side of the branch picked (local when none was).
    @State private var browseTab: WorktreeStart?
    @State private var detent = Self.part
    @FocusState private var searching: Bool
    @FocusState private var naming: Bool
    @Environment(\.dismiss) private var dismiss

    /// A remote copy older than this is likely missing newer branches, and the screen says so.
    private let staleAfter: TimeInterval = 7 * 86_400
    private static let part = PresentationDetent.fraction(0.85)

    private struct Warning: Identifiable {
        let text: String
        var symbol: String?
        var color = Color(Tokens.Status.attention)
        var id: String { text }
    }

    private var browsing: Bool { model.worktree == false }

    var body: some View {
        let picker = model.picker(query: query)
        let warnings = warnings(picker)
        NavigationStack {
            ThemedList {
                if model.offersWorktree {
                    Section {
                        worktreeSwitch
                        if model.worktree { nameRow }
                    } footer: {
                        if model.worktree, case .problem(let reason) = model.nameState { Text(reason).scaledFont(13).foregroundStyle(.red) }
                    }
                }
                if warnings.isEmpty == false { Section { said(warnings) }.listRowBackground(Color.clear) }
                Section {
                    branches(picker)
                } header: {
                    header(picker)
                } footer: {
                    footer(picker)
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Tokens.Space.s12)
            .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 44)
            .scrollDismissesKeyboard(.immediately)
            .floatingFoot { FloatingSearch(text: $query, prompt: Copy.newSessionBranchSearch(), focus: $searching) }
            .navigationTitle(Copy.phoneNewSessionBranchTitle())
            .navigationSubtitle(place)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(Copy.phoneServersClose())
                }
                if model.toClone == false {
                    ToolbarItem(placement: .topBarTrailing) { fetchButton(picker) }
                }
            }
        }
        .presentationDetents([Self.part, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: searching) { _, now in if now { detent = .large } }
        .smoothly(0.2, value: model.worktree)
    }

    // MARK: the worktree

    private var worktreeSwitch: some View {
        Toggle(isOn: Binding(get: { model.worktree }, set: { on in Task { await model.useWorktree(on) } })) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(Copy.newSessionNewWorktree()).scaledFont(16)
                Text(model.worktree ? Copy.phoneNewSessionFolderUntouched() : Copy.phoneNewSessionWorksInFolder()).scaledFont(13).foregroundStyle(.secondary)
            }
        }
    }

    /// The fixed `carrier/` prefix and the name, typed over in place and on as many lines as it takes, with the roll for another; the host checks a typed name a moment after the typing stops.
    private var nameRow: some View {
        let typed = Binding(get: { model.worktreeName }, set: { name in
            model.worktreeName = name.replacingOccurrences(of: "\n", with: "")
            if name.contains("\n") { naming = false }
        })
        return HStack(spacing: Tokens.Space.s8) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.none) {
                Text(worktreeBranchPrefix).foregroundStyle(.secondary)
                TextField(Copy.newSessionNamePlaceholder(), text: typed, axis: .vertical)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done).focused($naming)
                    .foregroundStyle(nameInvalid ? Color.red : .primary)
                    .accessibilityLabel(Copy.newSessionWorktreeName())
            }
            .font(.footnote.monospaced())
            Button { Task { await model.rollName() } } label: { Glyph(.refresh, size: 15).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.borderless).accessibilityLabel(Copy.newSessionSuggestAnother())
        }
        .task(id: model.worktreeName) { await model.verifyName() }
    }

    private var nameInvalid: Bool {
        if case .problem = model.nameState { true } else { false }
    }

    // MARK: branches

    /// The tab that is open: the worktree's own choice, or the folder's.
    private var openTab: WorktreeStart {
        browsing ? (browseTab ?? (model.startBranch?.hasPrefix("origin/") == true ? .remote : .local)) : model.startTab
    }

    /// What the list is of, with its two sides as chips and how many each has.
    private func header(_ picker: BranchPicker?) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            Text(browsing ? Copy.newSessionBranchOfFolder() : Copy.phoneNewSessionStartsFrom()).scaledFont(13, weight: .semibold).foregroundStyle(Color.secondary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Tokens.Space.s4)
            if model.hasStartTabs {
                ForEach(WorktreeStart.allCases, id: \.self) { tab in
                    FilterChip(title: "\(tab.tabTitle()) \(picker?.rows(tab).count ?? 0)", on: openTab == tab) {
                        if browsing { browseTab = tab } else { model.choose(startTab: tab) }
                    }
                }
            }
        }
        .textCase(nil)
    }

    /// The branches of the open tab, the chosen one first. A repository that is not on the server yet has them as one list.
    @ViewBuilder private func branches(_ picker: BranchPicker?) -> some View {
        let tab = model.hasStartTabs ? openTab : nil
        let listed = tab.map { picker?.rows($0) ?? [] } ?? (picker?.local ?? []) + (picker?.remote ?? [])
        let rows = listed.filter { chosen($0, on: tab) } + listed.filter { chosen($0, on: tab) == false }
        if rows.isEmpty {
            Text(tab.map(empty) ?? (query.isEmpty ? Copy.newSessionNoBranches() : Copy.newSessionNoBranchMatches(query: query))).scaledFont(14).foregroundStyle(.secondary)
        } else {
            ForEach(rows, id: \.name) { row($0, on: tab) }
        }
    }

    private func chosen(_ row: BranchRow, on tab: WorktreeStart?) -> Bool {
        browsing || tab == nil ? model.startBranch == row.name : model.startPoint?.chooses(row, on: tab!) ?? false
    }

    private func empty(_ tab: WorktreeStart) -> String {
        switch (tab, query.isEmpty) {
        case (.remote, true): Copy.newSessionNothingOnOrigin()
        case (.local, true): Copy.newSessionNoLocalBranch()
        case (.remote, false): Copy.newSessionNoRemoteMatch(query: query)
        case (.local, false): Copy.newSessionNoLocalMatch(query: query)
        }
    }

    /// A branch: its name with the folder part (`origin/`, `feature/`) quiet, and what is worth knowing of it under it; ticked when it is the one chosen.
    private func row(_ row: BranchRow, on tab: WorktreeStart?) -> some View {
        let chosen = chosen(row, on: tab)
        let cut = row.name.lastIndex(of: "/").map { row.name.index(after: $0) } ?? row.name.startIndex
        var notes = [
            row.isDefault ? Copy.newSessionBadgeDefault() : nil, row.checkedOut ? (browsing ? Copy.newSessionBadgeCurrent() : Copy.newSessionBadgeCheckedOut()) : nil,
            tab == .local && row.localOnly ? Copy.newSessionBadgeNotOnOrigin() : nil,
        ].compactMap { $0 }.map { Text($0) }
        if tab == .local { notes += [row.behindText(), row.notPushedText()].compactMap { $0 }.map { Text($0).foregroundStyle(Color(Tokens.Status.attention)) } }
        let detail = notes.dropFirst().reduce(notes.first) { line, note in line.map { Text("\($0) · \(note)") } }
        return Button {
            if let tab, browsing == false { model.choose(startBranch: row.name, on: tab) } else { model.choose(startBranch: row.name) }
            dismiss()
        } label: {
            CardRow(title: Text("\(Text(row.name[..<cut]).foregroundStyle(.secondary))\(Text(row.name[cut...]).fontWeight(chosen ? .semibold : .regular))"), detail: detail) {
                Glyph(row.name.hasPrefix("origin/") ? .cloud : .gitBranch, size: 16)
            } trailing: {
                if chosen { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.accentColor).accessibilityLabel(Copy.newSessionChosen()) }
            }
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: Tokens.Space.s2, leading: Tokens.Space.s14, bottom: Tokens.Space.s2, trailing: Tokens.Space.s14))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: what the choice does

    /// The branches are on screen from what is on disk and the fetch brings them up to date.
    private func fetchButton(_ picker: BranchPicker?) -> some View {
        Button { Task { await model.fetchNow() } } label: { Glyph(.refresh, size: 17).glyphSpinning(model.fetching) }
            .disabled(model.fetching)
            .accessibilityLabel(Copy.newSessionFetchNow())
            .accessibilityValue(model.fetching ? Copy.newSessionFetching() : picker?.fetched ?? "")
            .accessibilityHint(Copy.newSessionFetchHelp())
    }

    private func warnings(_ picker: BranchPicker?) -> [Warning] {
        var all: [Warning] = []
        if browsing == false, let warning = model.startWarning { all.append(Warning(text: warning, symbol: "exclamationmark.triangle")) }
        if let warning = model.warning, browsing == false || model.branchChange != nil { all.append(Warning(text: warning, symbol: "exclamationmark.triangle")) }
        if model.toClone == false {
            let at = model.workspace?.fetchedAt
            if let unreachable = picker?.unreachable {
                all.append(Warning(text: unreachable, symbol: "wifi.slash"))
            } else if at.map({ Date().timeIntervalSince1970 - Double($0) / 1000 > staleAfter }) ?? true {
                all.append(Warning(text: Copy.newSessionStale()))
            }
        }
        if let problem = model.fetchProblem { all.append(Warning(text: problem, symbol: "xmark.octagon", color: .red)) }
        return all
    }

    private func said(_ warnings: [Warning]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            ForEach(warnings) { warning in
                Group {
                    if let symbol = warning.symbol { Label(warning.text, systemImage: symbol) } else { Text(warning.text) }
                }
                .foregroundStyle(warning.color)
            }
        }
        .scaledFont(13)
    }

    /// When the last fetch ran, or where the branches come from, and in the folder itself what picking another one does.
    private func footer(_ picker: BranchPicker?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            if model.toClone { Text(Copy.newSessionBranchesFromGitHub()) } else if let fetched = picker?.fetched { Text(model.fetching ? Copy.newSessionFetching() : fetched) }
            if browsing { Text(Copy.newSessionBrowseSummary()) }
        }
        .scaledFont(13)
    }
}
