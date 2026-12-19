import CarrierCore
import CarrierUI
import SwiftUI

/// Where the session works, from the branch chip: a new worktree (its name, and the branch it starts from, local or remote, with when the last fetch ran) or the folder itself (the branch it is switched to when the message is sent). The rules, the warnings
/// (not pushed, behind origin, uncommitted files) and the lists are the Mac's (`NewSessionModel`); choosing changes the draft at once, and the back button is the way out.
struct BranchView: View {
    @Bindable var model: NewSessionModel
    @State private var query = ""
    /// The folder's own tab: it opens on the side of the branch picked (local when none was).
    @State private var browseTab: WorktreeStart?
    @State private var changed = 0

    /// A remote copy older than this is likely missing newer branches, and the screen says so.
    private let staleAfter: TimeInterval = 7 * 86_400

    private var browsing: Bool { model.worktree == false }

    var body: some View {
        let picker = model.picker(query: query)
        List {
            if model.offersWorktree { Section { whereItWorks }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
            if model.worktree { Section { nameField } header: { Text(Copy.phoneNewSessionNameLabel()).sectionTitle() } footer: { nameProblem } }
            Section {
                tabs(picker)
                branches(picker)
            } header: {
                HStack {
                    Text(browsing ? Copy.newSessionBranchOfFolder() : Copy.phoneNewSessionStartsFrom()).sectionTitle()
                    Spacer()
                    if model.toClone == false { fetchButton(picker) }
                }
            } footer: {
                footer(picker)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Copy.phoneNewSessionBranchTitle())
        .navigationSubtitle(model.folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: Copy.newSessionBranchSearch())
        .animation(.smooth(duration: 0.2), value: model.worktree)
    }

    // MARK: where

    /// The folder itself or a new worktree, as two segments with what each means under them.
    private var whereItWorks: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Picker(Copy.newSessionWhereItWorks(), selection: Binding(get: { model.worktree }, set: { on in Task { await model.useWorktree(on) } })) {
                Text(Copy.newSessionNewWorktree()).tag(true)
                Text(Copy.newSessionCurrentFolder()).tag(false)
            }
            .pickerStyle(.segmented)
            Text(model.worktree ? Copy.newSessionWhereWorktreeDetail() : Copy.newSessionWhereFolderDetail(branch: model.workspace?.branch ?? Copy.newSessionDetachedHead()))
                .scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Tokens.Space.s8)
        }
        .padding(.vertical, Tokens.Space.s4)
    }

    /// The fixed `carrier/` prefix and the name, typed over in place, with the roll for another; the host checks a typed name a moment after the typing stops.
    private var nameField: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(.gitBranch, size: 14).foregroundStyle(.secondary).accessibilityHidden(true)
            HStack(spacing: 0) {
                Text(worktreeBranchPrefix).foregroundStyle(.secondary)
                TextField(Copy.newSessionNamePlaceholder(), text: $model.worktreeName)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().foregroundStyle(nameInvalid ? Color.red : .primary)
                    .accessibilityLabel(Copy.newSessionWorktreeName())
            }
            .font(.callout.monospaced())
            Button { Task { await model.rollName() } } label: { Glyph(.refresh, size: 15).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.borderless).accessibilityLabel(Copy.newSessionSuggestAnother())
        }
        .task(id: model.worktreeName) { await model.verifyName() }
    }

    private var nameInvalid: Bool {
        if case .problem = model.nameState { true } else { false }
    }

    @ViewBuilder private var nameProblem: some View {
        if case .problem(let reason) = model.nameState { Text(reason).scaledFont(13).foregroundStyle(.red) }
    }

    // MARK: branches

    /// The tab that is open: the worktree's own choice, or the folder's.
    private var openTab: WorktreeStart {
        browsing ? (browseTab ?? (model.startBranch?.hasPrefix("origin/") == true ? .remote : .local)) : model.startTab
    }

    @ViewBuilder private func tabs(_ picker: BranchPicker?) -> some View {
        if model.hasStartTabs {
            Picker(Copy.phoneNewSessionStartsFrom(), selection: Binding(get: { openTab }, set: { if browsing { browseTab = $0 } else { model.choose(startTab: $0) } })) {
                ForEach(WorktreeStart.allCases, id: \.self) { Text("\($0.tabTitle()) \(picker?.rows($0).count ?? 0)").tag($0) }
            }
            .pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
    }

    @ViewBuilder private func branches(_ picker: BranchPicker?) -> some View {
        if model.hasStartTabs {
            let rows = picker?.rows(openTab) ?? []
            if rows.isEmpty {
                Text(empty(openTab)).scaledFont(14).foregroundStyle(.secondary)
            } else {
                ForEach(rows, id: \.name) { row($0, on: openTab) }
            }
        } else {
            // a repository that is not on the server yet has its branches as one list
            let rows = (picker?.local ?? []) + (picker?.remote ?? [])
            if rows.isEmpty { Text(query.isEmpty ? Copy.newSessionNoBranches() : Copy.newSessionNoBranchMatches(query: query)).scaledFont(14).foregroundStyle(.secondary) }
            ForEach(rows, id: \.name) { row($0, on: nil) }
        }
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
        let chosen = browsing || tab == nil ? model.startBranch == row.name : model.startPoint?.chooses(row, on: tab!) ?? false
        let cut = row.name.lastIndex(of: "/").map { row.name.index(after: $0) } ?? row.name.startIndex
        let notes = [
            row.isDefault ? Copy.newSessionBadgeDefault() : nil, row.checkedOut ? (browsing ? Copy.newSessionBadgeCurrent() : Copy.newSessionBadgeCheckedOut()) : nil,
            tab == .local && row.localOnly ? Copy.newSessionBadgeNotOnOrigin() : nil,
        ].compactMap { $0 }
        let warnings = tab == .local ? [row.behindText(), row.notPushedText()].compactMap { $0 } : []
        return Button {
            if let tab, browsing == false { model.choose(startBranch: row.name, on: tab) } else { model.choose(startBranch: row.name) }
        } label: {
            HStack(spacing: Tokens.Space.s12) {
                Glyph(row.name.hasPrefix("origin/") ? .cloud : .gitBranch, size: 16).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text("\(Text(row.name[..<cut]).foregroundStyle(.secondary))\(Text(row.name[cut...]).fontWeight(chosen ? .semibold : .medium))").scaledFont(16).lineLimit(1).truncationMode(.middle)
                    if notes.isEmpty == false || warnings.isEmpty == false {
                        HStack(spacing: Tokens.Space.s6) {
                            if notes.isEmpty == false { Text(notes.joined(separator: " · ")).foregroundStyle(.secondary) }
                            ForEach(warnings, id: \.self) { Text($0).foregroundStyle(Color(Tokens.Status.attention)) }
                        }
                        .scaledFont(12).lineLimit(1)
                    }
                }
                Spacer(minLength: Tokens.Space.s4)
                if chosen { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.accentColor).accessibilityLabel(Copy.newSessionChosen()) }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: what the choice does

    /// "Fetched 3 minutes ago" with Fetch now: the branches are on screen from what is on disk and the fetch brings them up to date.
    private func fetchButton(_ picker: BranchPicker?) -> some View {
        Button { Task { await model.fetchNow() } } label: {
            Label {
                Text(model.fetching ? Copy.newSessionFetching() : (picker?.fetched ?? Copy.newSessionFetchNow()))
            } icon: {
                Glyph(.refresh, size: 12).glyphSpinning(model.fetching)
            }
            .scaledFont(12, weight: .medium).textCase(nil)
        }
        .buttonStyle(.borderless).disabled(model.fetching).accessibilityLabel(Copy.newSessionFetchNow()).accessibilityHint(Copy.newSessionFetchHelp())
    }

    @ViewBuilder private func footer(_ picker: BranchPicker?) -> some View {
        let at = model.workspace?.fetchedAt
        let stale = at.map { Date().timeIntervalSince1970 - Double($0) / 1000 > staleAfter } ?? true
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            if browsing {
                Text(Copy.newSessionBrowseSummary())
            } else if let warning = model.startWarning {
                Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(Color(Tokens.Status.attention))
            }
            if let warning = model.warning, browsing == false || model.branchChange != nil {
                Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(Color(Tokens.Status.attention))
            }
            if model.toClone { Text(Copy.newSessionBranchesFromGitHub()) }
            else if let unreachable = picker?.unreachable { Label(unreachable, systemImage: "wifi.slash").foregroundStyle(Color(Tokens.Status.attention)) }
            else if stale { Text(Copy.newSessionStale()).foregroundStyle(Color(Tokens.Status.attention)) }
            if let problem = model.fetchProblem { Label(problem, systemImage: "xmark.octagon").foregroundStyle(.red) }
        }
        .scaledFont(13)
    }
}

private extension View {
    func sectionTitle() -> some View { scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil) }
}
