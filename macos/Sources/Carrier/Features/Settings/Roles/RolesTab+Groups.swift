import CarrierCore
import AppKit
import CarrierUI
import SwiftUI

// The groups of a role's screen (Who, Persona, Skills, When it runs out of tokens and, for an extra reviewer, Remove), which RolesTab.swift puts together. Every field of one sends its own request
// as it changes (`RoleEdits.swift`), an extra reviewer's pointing at it by its key; a refusal is shown under its group.

extension RolesTabView {
    /// The words of a refusal, under the group it came from.
    @ViewBuilder func refusal(_ group: String) -> some View {
        if let text = problems[group] { ProblemLine(text: text, size: 11).textSelection(.enabled).padding(.vertical, Tokens.Space.s8) }
    }

    /// Who signs and, for an extra reviewer, what it is called and what it looks at; then its model.
    func who(_ row: RoleRow, role: RoleSlot, page: RolesPage) -> some View {
        SettingsGroup(id: "who", title: Copy.rolesGroupWho(), footer: newReviewer?.hint(in: page) ?? page.identityFooter(for: row)) {
            if row.slot.isExtra {
                SettingsTabRow(title: Copy.rolesExtraNameTitle(), detail: Copy.rolesExtraNameDetail(), first: true) {
                    CommitField(label: Copy.rolesExtraNameTitle(), text: row.name ?? "", width: settingsSelectWidth, mono: false, prompt: Copy.rolesNewReviewer()) { await rename(role, to: $0) }
                        .id(row.id)
                }
                SettingsTabRow(title: Copy.rolesExtraTypeTitle(), detail: Copy.rolesExtraTypeDetail()) {
                    CommitField(label: Copy.rolesExtraTypeTitle(), text: row.type ?? "", width: settingsSelectWidth, mono: true) { await retype(role, to: $0) }
                        .id(row.id)
                }
            }
            SettingsTabRow(id: "identity", title: Copy.rolesIdentity(), detail: row.identityDetail(), first: row.slot.isExtra == false) {
                HStack(spacing: Tokens.Space.s8) {
                    identityPicker(row, role: role, page: page)
                    openIdentity(row)
                }
            }
            sharedWith(row, page: page)
            SettingsTabRow(id: "model", title: Copy.rolesModel(), detail: row.providerMissing ? Copy.rolesModelNotAccount() : Copy.rolesModelDetail()) {
                ModelPickerButton(
                    provider: row.fields.provider, model: row.fields.model, effort: row.fields.effort,
                    accounts: pickerAccounts(page: page, current: [row.fields.provider]), catalog: catalog
                ) { pick in
                    switch pick {
                    case .account(let account, let model):
                        // the model belongs to the account's provider: written together, in one save
                        let changes = (account != row.fields.provider ? [RoleChange.provider(account)] : []) + (model.map { [RoleChange.model($0)] } ?? [])
                        if changes.isEmpty == false { Task { await save(changes, role: role) } }
                    case .effort(let level): Task { await save(.effort(level.isEmpty ? nil : level), role: role) }
                    case .none, .inherit: break
                    }
                }
            }
            refusal("who")
        }
    }

    /// A name or a type: kept in the draft of a reviewer being added, else sent pointing at the reviewer by its key. false puts the text back.
    private func rename(_ role: RoleSlot, to name: String) async -> Bool {
        if role == .draft { return await fillNew { $0.name = name } }
        guard let change = role.renamed(name) else { return false }
        return await saveDetails(change, group: "who")
    }

    private func retype(_ role: RoleSlot, to type: String) async -> Bool {
        if role == .draft { return await fillNew { $0.type = type } }
        guard let change = role.retyped(type) else { return false }
        return await saveDetails(change, group: "who")
    }

    func persona(_ row: RoleRow, role: RoleSlot) -> some View {
        SettingsGroup(id: "persona", title: Copy.rolesGroupPersona()) {
            SettingsTabRow(id: "persona-name", title: Copy.rolesPersonaName(), detail: Copy.rolesPersonaNameDetail(), first: true) {
                CommitField(label: Copy.rolesPersonaName(), text: row.fields.persona?.name ?? "", width: settingsSelectWidth, mono: false, prompt: Copy.rolesNone()) {
                    await saveDetails(role.persona(name: blankIsNil($0), prompt: row.fields.persona?.prompt), group: "persona")
                }
                .id(row.id)
            }
            SettingsStackedRow(id: "persona-prompt", title: Copy.rolesPersonaPrompt(), detail: Copy.rolesPersonaPromptDetail()) {
                CommitEditor(label: Copy.rolesPersonaPrompt(), text: row.fields.persona?.prompt ?? "", prompt: Copy.rolesNone()) {
                    await saveDetails(role.persona(name: row.fields.persona?.name, prompt: blankIsNil($0)), group: "persona")
                }
                .id(row.id)
            }
            refusal("persona")
        }
    }

    /// What the engine runs in each stage of the role, from the file (`RoleRow.resolvedStages`), and where each name comes from. With the engine's `skills` capability each stage is a field that sends its own request (`RoleSlot.skill`)
    /// and shows what the file resolves to afterwards; without it the names are shown and cannot be changed. `RolesReadinessTests` keeps Solve's names equal to the contract fixture.
    func skills(_ row: RoleRow, role: RoleSlot) -> some View {
        let editable = row.editsSkills(engineAnnounces: canEditSkills)
        // the stages pick from the account's list when the engine can list it and the role is in the file (the reviewer being added has no account to ask)
        let picks = canListSkills && role != .draft
        // and a skill can be written for a stage when the engine can create one, the list can say it is there afterwards and the stage can be chosen
        let creates = picks && canCreateSkills && editable && row.off == false
        let list = skillLists.state(for: role)
        // a skill the person named that a list that is not approximate does not hold: said above the group, once for each, with a way to create it where a skill may have that name
        let missing = canListSkills ? row.missingSkills(list: list) : []
        return Group {
            if missing.isEmpty == false {
                SettingsGroup(title: "") {
                    VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                        ForEach(missing, id: \.name) { item in
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s12) {
                                ProblemLine(text: skillMissingSentence(item.name), size: 12).textSelection(.enabled)
                                Spacer(minLength: 0)
                                if creates, skillNameProblem(item.name) == nil {
                                    Button { skillSheet = SkillSheetRequest(stage: item.stage, name: item.name) } label: { Label(Copy.rolesPickerCreate(name: item.name), icon: .plus).labelStyle(.titleAndIcon) }
                                        .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s8)
                }
            }
            skillsGroup(row, role: role, editable: editable, picks: picks, creates: creates, list: list)
        }
    }

    private func skillsGroup(_ row: RoleRow, role: RoleSlot, editable: Bool, picks: Bool, creates: Bool, list: SkillListState?) -> some View {
        // the answer beside a stage: from the account's list, so an engine that cannot list says nothing
        func answer(_ resolved: ResolvedStage) -> SkillAnswer? { canListSkills ? row.skillAnswer(for: resolved, list: list) : nil }
        return SettingsGroup(id: "skills", title: Copy.rolesGroupSkills(), footer: Copy.rolesSkillsFooter()) {
            ForEach(Array(zip(row.guides(), row.resolvedStages())), id: \.1.id) { guide, resolved in
                let stage = guide.stage
                let presented = Binding(get: { skillSheet?.stage == stage }, set: { skillSheet = $0 ? SkillSheetRequest(stage: stage) : nil })
                SettingsTabRow(
                    id: resolved.id, title: resolved.stage.title, detail: resolved.stage.detail,
                    note: resolved.note(icon: row.fields.provider.flatMap { icons[$0] }),
                    titleAccessory: AnyView(StageInfoButton(guide: guide, open: presented) { SkillSheet(guide: guide, model: sheetModel(row, role: role, guide: guide, resolved: resolved, creates: creates)) })
                ) {
                    if editable {
                        SkillField(
                            stage: resolved, which: stage, label: Copy.rolesSkill(), picks: picks, list: list, answer: answer(resolved),
                            create: creates ? { skillSheet = SkillSheetRequest(stage: stage, name: $0) } : nil
                        ) {
                            let saved = await saveDetails(role.skill(stage, typed: $0), group: "skills")
                            if saved { bumpSkillField(row, resolved) }
                            return saved
                        }
                        .id("\(row.id).\(resolved.id).\(skillFields["\(row.id).\(resolved.id)", default: 0])")
                    } else {
                        SkillValue(stage: resolved, answer: answer(resolved))
                    }
                }
            }
            // an engine that cannot list the skills of an account leaves the group as it was; a role that is not in the file has no account to ask for
            if canListSkills, row.off == false, role != .draft { SkillListRow(state: list) { Task { await skillLists.askAgain(role) } } }
            SkillsGuideRow(stages: creates ? zip(row.guides(), row.resolvedStages()).map { (stage: $0.stage, title: $1.stage.title) } : []) { skillSheet = SkillSheetRequest(stage: $0) }
            refusal("skills")
        }
    }

    /// the file may hold another spelling of what was typed (a leading `/` goes, an empty field is the default again): this stage's field starts over from it, and no other
    private func bumpSkillField(_ row: RoleRow, _ resolved: ResolvedStage) {
        skillFields["\(row.id).\(resolved.id)", default: 0] += 1
    }

    /// The writing of a skill for a stage, for the sheet to hold while it is open: nil where the engine cannot create one. Once the account's list holds the new skill the stage is saved with it, as a typed name is.
    private func sheetModel(_ row: RoleRow, role: RoleSlot, guide: SkillGuide, resolved: ResolvedStage, creates: Bool) -> NewSkillSheet? {
        guard creates else { return nil }
        let names: [String]
        if case .read(let reply)? = skillLists.state(for: role) { names = reply.skills.map(\.name) } else { names = [] }
        return NewSkillSheet(
            stage: guide.stage, stageTitle: guide.title, icon: row.fields.provider.flatMap { icons[$0] }, listed: names, name: skillSheet?.name,
            actions: NewSkillSheet.Actions(
                create: NewSkillSheet.socketCreate(),
                list: {
                    await skillLists.askAgain(role)
                    return skillLists.state(for: role)
                },
                choose: { name in
                    let saved = await saveDetails(role.skill(guide.stage, typed: name), group: "skills")
                    if saved { bumpSkillField(row, resolved) }
                    return saved ? .saved : .refused(problems["skills"] ?? "")
                }))
    }

    func tokens(_ row: RoleRow, role: RoleSlot, page: RolesPage) -> some View {
        SettingsGroup(id: "when-it-runs-out-of-tokens", title: Copy.rolesGroupTokens()) {
            // the lead or an extra reviewer with no steps of its own runs the Reviewer's, which this screen shows as such; its own steps are what it declares
            let own = row.ownSteps ? row.steps : []
            let inherits = row.ownSteps == false && switchedOn.contains(role) == false
            let on = own.isEmpty == false || switchedOn.contains(role)
            if row.ownSteps == false {
                // "Same as Reviewer" on: no steps of its own; off: the steps below, and the first one written gives it its own
                SettingsTabRow(title: Copy.rolesSameAsReviewer(), detail: Copy.rolesTakesReviewerSteps(steps: row.steps.isEmpty ? Copy.rolesNone() : row.steps.map(\.text).joined(separator: ", ")), first: true) {
                    Toggle(Copy.rolesSameAsReviewer(), isOn: Binding(get: { inherits }, set: { now in
                        if now { switchedOn.remove(role) } else { switchedOn.insert(role) }
                    })).labelsHidden().toggleStyle(.switch)
                }
            } else {
                SettingsTabRow(id: "switch-automatically", title: Copy.rolesSwitch(), detail: Copy.rolesSwitchDetail(), first: true) {
                    Toggle(Copy.rolesSwitch(), isOn: Binding(get: { on }, set: { now in
                        if now { switchedOn.insert(role) } else {
                            switchedOn.remove(role)
                            Task { _ = await saveDetails(role.failover(first: nil, second: nil), group: "tokens") }
                        }
                    })).labelsHidden().toggleStyle(.switch)
                }
            }
            if on {
                stepRow(Copy.rolesTryFirst(), detail: Copy.rolesTryFirstDetail(), step: own.first, own: own, role: role, page: page, index: 0)
                stepRow(Copy.rolesThenTry(), detail: Copy.rolesOptional(), step: own.dropFirst().first, own: own, role: role, page: page, index: 1)
            }
            if own.count > 2 {
                Text(Copy.rolesMoreSteps(count: own.count - 2))
                    .scaledFont(11).foregroundStyle(.secondary).padding(.vertical, Tokens.Space.s8)
            }
            refusal("tokens")
        }
    }

    /// Remove <name>, the last row of an extra reviewer's screen: it asks first (the alert of `RolesTabView`), says running epics keep it, and takes out the entry and nothing else.
    func removal(_ row: RoleRow) -> some View {
        SettingsGroup(title: "") {
            SettingsTabRow(title: Copy.rolesRemoveTitle(name: row.title()), detail: Copy.rolesRemoveDetail(), first: true) {
                Button(role: .destructive) { confirmingRemove = true } label: { Label(Copy.rolesRemoveButton(), icon: .trash) }
                    .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
            }
            refusal("remove")
        }
    }

    /// The other roles that work as the same account as this one, each a link to its screen.
    @ViewBuilder private func sharedWith(_ row: RoleRow, page: RolesPage) -> some View {
        let others = page.sharing(with: row)
        if others.isEmpty == false {
            SettingsTabRow(title: Copy.rolesSharedWithTitle(), detail: Copy.rolesSharedWithDetail()) {
                FlowLayout(spacing: Tokens.Space.s4) {
                    ForEach(others) { other in
                        Button(other.title()) { open(other.slot) }.buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
                    }
                }
                .frame(maxWidth: 280, alignment: .trailing)
            }
        }
    }

    private func blankIsNil(_ text: String) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }

    /// A step of the role's failover: a provider and, optionally, a model. Then can be taken back to None; First needs a provider before anything is written.
    private func stepRow(_ title: String, detail: String, step: FailoverStep?, own steps: [FailoverStep], role: RoleSlot, page: RolesPage, index: Int) -> some View {
        func write(_ own: FailoverStep?) {
            let first = index == 0 ? own : steps.first
            let second = index == 1 ? own : steps.dropFirst().first
            Task { _ = await saveDetails(role.failover(first: first, second: second), group: "tokens") }
        }
        return SettingsTabRow(title: title, detail: detail) {
            ModelPickerButton(
                provider: step?.provider, model: step?.model, effort: step?.effort, accounts: pickerAccounts(page: page, current: [step?.provider]), catalog: catalog,
                effortFallback: (label: Copy.rolesAsTheRole(), detail: Copy.rolesAsTheRoleDetail()), allowsDefaultModel: true, noneTitle: index == 1 ? Copy.rolesNoSecondStep() : nil, placeholder: index == 0 ? Copy.rolesChoose() : Copy.rolesNone()
            ) { pick in
                switch pick {
                case .account(let account, let model): write(FailoverStep(provider: account, model: model, effort: step?.effort))
                case .none: write(nil)
                case .inherit: break
                case .effort(let level):
                    // a level goes with a provider: with none yet there is nothing to write it on
                    if let step { write(FailoverStep(provider: step.provider, model: step.model, effort: level.isEmpty ? nil : level)) }
                }
            }
        }
    }

    /// The accounts the picker offers: the ones that can work now, and the one the role already names.
    private func pickerAccounts(page: RolesPage, current: [String?]) -> [PickerAccount] {
        let reply: HostProviders? = if case .reply(let reply) = providers.outcome { reply } else { nil }
        return CarrierCore.pickerAccounts(reply, declared: page.accounts, icons: icons, current: current.compactMap { $0 })
    }

    /// The chevron of the Identity row: the identity's own screen, where it can sign and which roles sign as it; none while the role has no identity the registry knows.
    @ViewBuilder private func openIdentity(_ row: RoleRow) -> some View {
        if let key = row.identity.key {
            Button { go(SettingsPlace(.identities, path: [key])) } label: { Glyph(.chevronRight, size: 13, bold: true) }
                .buttonStyle(HoverTextButtonStyle(tint: nil)).accessibilityLabel(Copy.identitiesOpenIdentity()).help(Copy.identitiesOpenIdentity())
        }
    }

    /// The bots of the registry and the person's own login; a profile that is no longer there stays, marked, and picking it again is a no-op.
    private func identityPicker(_ row: RoleRow, role: RoleSlot, page: RolesPage) -> some View {
        let current: String
        switch row.identity {
        case .forge(let bot): current = "bot:" + bot
        case .gh: current = "gh"
        case .missing, .unset: current = "keep"
        }
        var values: [String] = [], items: [String] = []
        if current == "keep" {
            values.append("keep")
            items.append(row.fields.profile.map { Copy.rolesMissingProfile(profile: $0) } ?? Copy.rolesNotSet())
        }
        values += page.bots.names.map { "bot:" + $0 }
        items += page.bots.names
        values.append("gh")
        items.append(Copy.rolesIdentityGh())
        let index = Binding<Int>(
            get: { values.firstIndex(of: current) ?? 0 },
            set: { next in
                let choice = values[next]
                if choice == "gh" { Task { await save(.gh, role: role) } }
                else if choice.hasPrefix("bot:") { Task { await save(.bot(String(choice.dropFirst(4))), role: role) } }
            }
        )
        return SelectMenu(items: items, selection: index).accessibilityLabel(Copy.rolesIdentity())
    }
}
