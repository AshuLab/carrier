import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Roles page of Settings (docs/specs/agents-in-settings.md), two kinds of screen, each a place of the window's history (‹ ›) as the Providers and
/// Dictation pages have: the first (whether the roles are set up, and the three roles of an epic joined by a rail) and one for each role, with its
/// Who, Persona, Skills and When it runs out of tokens groups. It reads `engine.json`, `providers.json` and the Agent Forge registry (`rolesPage`, tested
/// in `RolesPageTests`); a role's screen sends one field of one role as it changes (`editRole` and the other requests of `EngineConfigChange`: the engine writes `engine.json`,
/// and `carrier config` does when none answers, `src/config/role-edit.ts`). The page has no automated test; what its screens send is `RoleEdits.swift` (`RoleEditsTests`).
/// An extra reviewer's screen is the same as the Reviewer's with its name and type, and Remove (the draft of one being added has every group but Remove, and Add in the toolbar): editable when the engine announces `extraReviewers` (`canEditExtras`), else shown only (`ExtraReviewerScreen`).
struct RolesTabView: View {
    /// Where the page is: nothing for the first screen, or the path of a role (`RoleSlot.name`).
    var place = SettingsPlace(.roles)
    var go: (SettingsPlace) -> Void = { _ in }
    /// The engine's hello lists `extraReviewers`: an extra reviewer can be added, changed and removed.
    var canEditExtras = false
    /// The engine's hello lists `skills`: the Skills group is a field per stage; without it the group shows what the file has and cannot change it.
    var canEditSkills = false
    /// The engine's hello lists `skillList`: the Skills group picks from the list and shows a dot for each skill, and says whose list it is, how many skills it holds and when it was read; without it the group is as it was.
    var canListSkills = false
    @ObservedObject private var start = StartController.shared
    @State private var page: RolesPage?
    /// why the last change was refused, in words and under the group it was made in (`who`, `persona`, `skills`, `tokens`, `remove`); nothing was written
    @State var problems: [String: String] = [:]
    /// Switch automatically turned on for a role that has no first step yet: nothing is written until it has one
    @State var switchedOn: Set<RoleSlot> = []
    /// the Lead reviewer's switch is on in the page and the file has no role yet: what is chosen waits here until the role is whole
    @State var turningOnLead = false
    /// counts the saves of a skill: each starts the fields of the Skills group over from the file, so a field shows what was resolved and not what was typed
    @State var skillFields: [String: Int] = [:]
    @State var leadDraft = LeadReviewerDraft()
    /// Add was chosen: what is filled in waits here, as the lead's does, until the person presses Add in the toolbar (it needs what the engine wants to write the entry whole). nil on any other screen.
    @State var newReviewer: NewExtraReviewer?
    /// the reviewer being added is on its way to the engine: a second request cannot go out (a double press of Add would send two)
    @State var addingReviewer = false
    /// what the requests after Add (persona, skills, steps) were refused with, by group: the screen of the saved reviewer shows it, since changing screen clears what the last one said
    @State var carriedProblems: [String: String] = [:]
    @Environment(\.settingsSave) private var saver
    @State private var owner = UUID()
    @State var confirmingRemove = false
    /// `load` has read the files once: until then the page has nothing to say, not even that the engine is not configured
    @State private var loaded = false
    /// the icon of each account by the harness it runs
    @State var icons: [String: String] = [:]
    let catalog = ModelCatalog.shared
    let providers = AppHealth.providers
    /// the skills each role's account has, as its harness lists them: asked when the page opens, when a role's provider changes and when the person asks again
    let skillLists = AppHealth.skillLists

    private var role: RoleSlot? { place.path.first.flatMap(RoleSlot.init(name:)) }

    var body: some View {
        SettingsPageBody {
            if let page {
                if let newReviewer, place.path.first == RoleSlot.draftPlaceName {
                    let row = newReviewer.row(in: page)
                    detail(row, role: .draft, page: page.adding(row))
                } else if let role, let row = page.rows.first(where: { $0.slot == role }) {
                    if row.slot.isExtra, canEditExtras == false {
                        ExtraReviewerScreen(row: row, page: page, icons: icons, skillList: canListSkills ? skillLists.state(for: role) : nil, answers: canListSkills, open: open)
                    } else {
                        detail(turningOnLead && role == .lead ? leadDraft.shown(in: row) : row, role: role, page: page)
                    }
                } else {
                    first(page)
                }
                ReloadNote(ReloadStatus.shared)
            } else if loaded {
                Label(Copy.engineConfigUnreadable(), icon: .warningFilled)
                    .scaledFont(12).foregroundStyle(.orange)
            }
        }
        .id(place.path.first)
        .preference(key: SettingsTitleKey.self, value: title)
        .writingToolsBehavior(.disabled)
        .onAppear {
            load()
            askSkillLists(refresh: true)
        }
        .onChange(of: canListSkills) { askSkillLists() }
        // which accounts can work now is the Providers page's answer, asked again here so the picker does not offer one that was signed out
        .task { await providers.load() }
        .onChange(of: start.configExists) { load() }
        // what a screen said or was waiting for (a refusal, the lead reviewer being turned on) belongs to that screen
        .onChange(of: place) {
            problems = carriedProblems
            carriedProblems = [:]
            turningOnLead = false
            leadDraft = LeadReviewerDraft()
            // leaving the reviewer being added drops it
            if place.path.first != RoleSlot.draftPlaceName { newReviewer = nil }
            publish()
        }
        .onChange(of: newReviewer) { publish() }
        .onChange(of: addingReviewer) { publish() }
        .onDisappear { saver?.clear(owner) }
        .alert(Copy.rolesRemoveAlert(name: shownRow?.title() ?? ""), isPresented: $confirmingRemove) {
            Button(Copy.rolesRemoveCancel(), role: .cancel) {}
            Button(Copy.rolesRemoveConfirm(), role: .destructive) { remove() }
        } message: {
            Text(Copy.rolesRemoveMessage())
        }
        // back from Terminal or an editor, where the config or the registry may have changed
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in load() }
    }

    /// What the toolbar says of a role's screen: its name and, under it, the model, the effort and who it works as.
    private var title: SettingsTitle? { shownRow.map { SettingsTitle(text: $0.title(), subtitle: $0.headline()) } }

    /// The role the open screen is of, as it is shown: with what is chosen for the Lead reviewer being turned on, or the reviewer being added.
    private var shownRow: RoleRow? {
        guard let page else { return nil }
        if let newReviewer, place.path.first == RoleSlot.draftPlaceName { return newReviewer.row(in: page) }
        guard let role, let row = page.rows.first(where: { $0.slot == role }) else { return nil }
        return turningOnLead && role == .lead ? leadDraft.shown(in: row) : row
    }

    func open(_ role: RoleSlot) { go(SettingsPlace(.roles, path: [role.name])) }

    private func load() {
        let providers = try? Data(contentsOf: URL(fileURLWithPath: CarrierPlaces().providers))
        problems = [:]
        icons = accountIcons(providersJSON: providers)
        page = currentConfig().flatMap { rolesPage(config: $0, providers: providers, bots: forgeBots(registry: currentForgeRegistry())) }
        loaded = true
        askSkillLists()
        publish()
        // a role that is gone from the file (removed, or the file changed), or a draft that is gone, takes the window back to Roles instead of leaving a screen with no title
        if let page, let name = place.path.first, name == RoleSlot.draftPlaceName ? newReviewer == nil : page.rows.contains(where: { $0.slot.name == name }) == false {
            go(SettingsPlace(.roles))
        }
    }

    /// Asks the engine for the skill list of each role that is in the file and has none, or whose provider changed (`refresh`: of every one, as when the page opens). The engine keeps an answer for 60 seconds.
    private func askSkillLists(refresh: Bool = false) {
        guard canListSkills, let page else { return }
        let roles = page.rows.filter { $0.off == false && $0.slot != .draft }.map { (slot: $0.slot, provider: $0.fields.provider) }
        Task { await skillLists.ensure(roles, refresh: refresh) }
    }

    /// Sends the change, then reads the file back so the page shows what is there, whether it was saved or refused.
    func save(_ change: RoleChange, role: RoleSlot) async {
        await save([change], role: role)
    }

    /// Several changes of one pick are one request: the engine writes them together or not at all.
    func save(_ changes: [RoleChange], role: RoleSlot) async {
        if role == .lead, turningOnLead { await fillLead(changes) } else if role == .draft { _ = await fillNew { draft in changes.forEach { draft.apply($0) } } } else { _ = await saveDetails(role.edit(changes), group: "who") }
    }

    /// The Persona and failover groups, a name, a type and Remove send through here, then read the file back; true when it was saved.
    func saveDetails(_ change: EngineConfigChange, group: String) async -> Bool {
        // the reviewer being added has no entry to write into: what the Persona, Skills and steps groups send waits in the draft until Add
        if var draft = newReviewer, place.path.first == RoleSlot.draftPlaceName, draft.record(change) {
            newReviewer = draft
            problems = [:]
            return true
        }
        let result = await saveToEngine(change)
        load()
        problems = result.problem.map { [group: $0] } ?? [:]
        return result == .saved
    }

    /// A choice for the role being turned on: kept in the draft, and sent only when identity, provider and model are all there.
    private func fillLead(_ changes: [RoleChange]) async {
        changes.forEach { leadDraft.apply($0) }
        guard leadDraft.isComplete else { return }
        let result = await saveToEngine(.leadReviewer(leadDraft))
        if result == .saved {
            turningOnLead = false
            leadDraft = LeadReviewerDraft()
        }
        load()
        problems = result.problem.map { ["who": $0] } ?? [:]
    }

    /// A choice for the reviewer being added: kept in the draft; it is sent when the person presses Add. A change that arrives while the request is on its way is put back.
    func fillNew(_ change: (inout NewExtraReviewer) -> Void) async -> Bool {
        if addingReviewer { return false }
        guard var next = newReviewer else { return true }
        change(&next)
        newReviewer = next
        return true
    }

    /// Add: sends the reviewer being added when it has a name, a type, an identity, an account and a model, and its name is not another reviewer's. Once the engine has written it
    /// the persona, skills and steps that were filled in go one request each, and the person is on the screen of the saved reviewer; when the engine refuses the entry the draft stays,
    /// with the engine's words, and when it refuses one of the rest the saved reviewer's screen says so under that group.
    func sendNew() async {
        guard addingReviewer == false, let page, let draft = newReviewer, let request = draft.request, draft.nameTaken(in: page) == false else { return }
        addingReviewer = true
        defer { addingReviewer = false }
        let result = await saveToEngine(.addExtraReviewer(request))
        load()
        problems = result.problem.map { ["who": $0] } ?? [:]
        guard result == .saved else { return }
        // the engine gave it its key; its name is unique among the reviewers
        let added = self.page?.rows.first { $0.name == request.name.trimmingCharacters(in: .whitespacesAndNewlines) }
        var refused: [String: String] = [:]
        if let slot = added?.slot {
            for change in draft.followUps(for: slot) {
                let followUp = await saveToEngine(change)
                if let problem = followUp.problem { refused[Self.group(of: change)] = problem }
            }
            load()
        }
        newReviewer = nil
        carriedProblems = refused
        go(added.map { SettingsPlace(.roles, path: [$0.slot.name]) } ?? SettingsPlace(.roles))
    }

    /// The group of a screen a change was made in, where a refusal of it is said.
    private static func group(of change: EngineConfigChange) -> String {
        switch change {
        case .extraReviewerPersona: "persona"
        case .extraReviewerSkills: "skills"
        default: "tokens"
        }
    }

    /// Add is the toolbar's: on while the draft has what the engine needs and nothing is on its way, and it sends what the fields hold now.
    private func publish() {
        guard place.path.first == RoleSlot.draftPlaceName, let draft = newReviewer, let page else { return saver?.clear(owner) ?? () }
        saver?.set(owner, title: Copy.rolesParallelAdd(), icon: .plus, enabled: draft.isComplete && draft.nameTaken(in: page) == false && addingReviewer == false) {
            Task { await sendNew() }
        }
    }

    private func setLeadSwitch(on: Bool, row: RoleRow) {
        leadDraft = LeadReviewerDraft()
        problems = [:]
        if on {
            turningOnLead = true
        } else if row.off {
            turningOnLead = false
        } else {
            turningOnLead = false
            Task { _ = await saveDetails(.leadReviewer(nil), group: "who") }
        }
    }

    /// Remove, once the alert said what it does: the other reviewers stay as they were and the window goes back to Roles.
    private func remove() {
        guard let change = role?.removal else { return }
        Task { if await saveDetails(change, group: "remove") { go(SettingsPlace(.roles)) } }
    }

    /// Add a reviewer: the screen of a reviewer that is not in the file yet.
    private func add() {
        newReviewer = NewExtraReviewer()
        problems = [:]
        go(SettingsPlace(.roles, path: [RoleSlot.draftPlaceName]))
    }

    /// The first screen: whether the roles are set up, the roles of an epic and Add a reviewer.
    @ViewBuilder private func first(_ page: RolesPage) -> some View {
        let readiness = rolesReadiness(page)
        let offer = ExtraReviewerOffer(canEdit: canEditExtras, page: page)
        SettingsGroup(title: "") { RolesStatusCard(readiness: readiness, open: open) }
        SettingsGroup(id: EpicRail.groupID, title: EpicRail.group) {
            EpicRail(page: page, readiness: readiness, icons: icons, open: open)
        }
        // a group of its own under the rail, so adding a reviewer is not read as one more step of the epic; an engine that does not announce
        // `extraReviewers` cannot write one: the row says so instead of going missing
        SettingsGroup(title: Copy.rolesParallelGroup(), footer: Copy.rolesRailFoot()) {
            SettingsTabRow(title: Copy.rolesParallelAdd(), detail: offer.addDetail(), first: true) {
                HStack(spacing: Tokens.Space.s12) {
                    ReviewerMeter(used: 1 + offer.count, max: 1 + RoleSlot.maxExtra)
                    Button(action: add) { Label(Copy.rolesParallelAdd(), icon: .plus) }
                        .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).disabled(offer.canAdd == false)
                }
            }
        }
    }

    private func detail(_ row: RoleRow, role: RoleSlot, page: RolesPage) -> some View {
        // a Group and not a stack: the groups below are sections of the page's form
        Group {
            if row.hasSwitch {
                SettingsGroup(title: "", footer: turningOnLead ? leadDraft.hint() : nil) {
                    SettingsTabRow(id: "use-a-lead-reviewer", title: Copy.rolesUseLead(), detail: row.switchDetail(), first: true) {
                        Toggle(Copy.rolesUseLead(), isOn: Binding(get: { row.usable(turningOn: turningOnLead) }, set: { setLeadSwitch(on: $0, row: row) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                }
            }
            SettingsGroup(title: "") {
                RoleHero(row: row, page: page, icons: icons)
                RoleFlowStrip(current: row.slot, rows: page.rows, open: open)
            }
            Group {
                who(row, role: role, page: page)
                persona(row, role: role)
                skills(row, role: role)
                tokens(row, role: role, page: page)
                // the reviewer being added has nothing to remove until it is saved
                if row.slot.isExtra, role != .draft { removal(row) }
            }
            // while the lead reviewer is off the rest of its page is shown, dimmed and not usable
            .opacity(row.usable(turningOn: turningOnLead) ? 1 : 0.4).disabled(row.usable(turningOn: turningOnLead) == false)
        }
    }
}

/// The skill of a stage as a field, with the label of where its name comes from before it: what the file resolves to, which the person types over (`CommitField`); an empty field is the role's default again.
/// With `picks` (the engine announces `skillList` and the role is in the file) it is a picker over the account's skill list instead (`SkillPicker`), which also takes a typed name; a choice is saved as a typed name is.
struct SkillField: View {
    @Environment(\.pieceTheme) private var theme
    let stage: ResolvedStage
    let which: SkillStage
    let label: String
    /// the stage picks from the account's list, whose state is `list` (nil before anything was asked); else it is a text field
    var picks = false
    var list: SkillListState?
    /// whether the list holds the skill, as a dot at the start; nil where there is nothing to say
    var answer: SkillAnswer?
    let commit: (String) async -> Bool

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            SkillDot(answer: answer)
            StatusChip(text: stage.skill.origin.text(), tint: stage.skill.origin == .solve ? .secondary : theme.accent)
            if picks {
                SkillPicker(list: list, stage: stage, which: which, label: "\(stage.stage.title), \(label)") { writes in Task { _ = await commit(writes) } }
            } else {
                CommitField(label: "\(stage.stage.title), \(label)", text: stage.typed, width: 160, mono: true, commit: commit)
            }
        }
    }
}

/// Whether the list holds the skill of a stage: one small dot, green found, orange a named skill the list lacks, grey for what cannot be told (an approximate list, a list that could not be read), for a skill that is off and for a Solve
/// default the list lacks, and a ring while the list is read. Why is in its tip and in what VoiceOver reads; with "Tell states apart by shape" on it is the state's symbol in its colour (`Disc`).
struct SkillDot: View {
    let answer: SkillAnswer?

    var body: some View {
        if let answer {
            let text = answer.text()
            Group {
                switch answer.dot {
                case .reading: ProgressView().controlSize(.mini)
                case .green: Disc(color: .green, mark: "", symbol: .check, size: 9)
                case .orange: Disc(color: .orange, mark: "", symbol: .close, size: 9)
                case .grey: Disc(color: .gray, mark: "", symbol: .dots, size: 9)
                }
            }
            .frame(width: 12, height: 12)
            .help(text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
        }
    }
}

/// The last row of a role's Skills group, editable or not: it opens the guide to writing a skill on GitHub.
struct SkillsGuideRow: View {
    var body: some View {
        SettingsTabRow(id: "skills-guide", title: Copy.rolesSkillsGuideTitle(), detail: Copy.rolesSkillsGuideDetail()) {
            Button { if let url = browserURL(skillGuideURL) { NSWorkspace.shared.open(url) } } label: { Label(Copy.rolesSkillsGuideButton(), icon: .externalLink) }
                .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
        }
    }
}

/// The skill of a stage as a value for an engine that cannot change it: its name in the box of a field, with the label of where the name comes from before it and, first, the dot of the list's answer.
struct SkillValue: View {
    @Environment(\.pieceTheme) private var theme
    let stage: ResolvedStage
    var answer: SkillAnswer?

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            SkillDot(answer: answer)
            Group {
                StatusChip(text: stage.skill.origin.text(), tint: stage.skill.origin == .solve ? .secondary : theme.accent)
                Text(stage.shown()).scaledFont(11.5, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled).help(stage.shown()) // a namespaced name is longer than the box: the whole of it in the tip, and it can be copied
                    .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5).frame(width: 124, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.primary.opacity(0.06)))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Copy.rolesSkill())
            .accessibilityValue(stage.spoken())
        }
    }
}
