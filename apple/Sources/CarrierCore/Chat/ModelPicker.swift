import Foundation

// What the Roles page's model picker lists: the accounts that can work now, the models a provider offers and the reasoning levels a role takes.
// The picker is the same panel the chat's message box has (providers as tabs, the models, the reasoning), for a role of an epic.

/// The icon file of a harness: Antigravity's is `antigravity`, the others are named after the harness.
public func providerIconName(harness: String) -> String { harness == "agy" ? "antigravity" : harness }

/// An account as a tab of the picker.
public struct PickerAccount: Equatable, Identifiable {
    public var name: String
    /// the harness the account runs, which says what models it offers; empty when it is not known
    public var harness: String
    public var icon: String
    /// signed in and found: the others are shown only when a role already names them
    public var ready: Bool
    public var id: String { name }

    public init(name: String, harness: String, icon: String, ready: Bool) {
        self.name = name
        self.harness = harness
        self.icon = icon
        self.ready = ready
    }
}

/// The accounts to offer: the ones `providers` says are ready, and `current` when a role already names it, even when it cannot work now (it
/// stays, marked, so what the file says is not hidden). With no answer from the host (not running, too old) every declared account is offered,
/// since nothing says it is not ready. `icons` is `accountIcons`: the mark of each account by its harness.
public func pickerAccounts(_ reply: HostProviders?, declared: [String], icons: [String: String], current: [String]) -> [PickerAccount] {
    func harness(of name: String, in reply: HostProviders?) -> String {
        if let found = reply?.accounts.first(where: { $0.name == name }) { return found.harness }
        // no answer: the icon names the harness back
        return icons[name].map { $0 == "antigravity" ? "agy" : $0 } ?? name
    }
    func account(_ name: String, ready: Bool) -> PickerAccount {
        let harness = harness(of: name, in: reply)
        return PickerAccount(name: name, harness: harness, icon: icons[name] ?? providerIconName(harness: harness), ready: ready)
    }
    guard let reply, reply.problem == nil else { return declared.map { account($0, ready: true) } }
    var names = reply.accounts.filter { $0.state == .ready && fleetRuns($0.harness) }.map(\.name)
    for name in current where name.isEmpty == false && names.contains(name) == false { names.append(name) }
    return names.map { name in account(name, ready: reply.accounts.first { $0.name == name }?.state == .ready) }
}

/// A model a provider offers, as a row of the list.
public struct ModelOption: Equatable, Identifiable, Codable {
    public var id: String
    public var label: String
    /// what the provider says about it, else its exact name when that says more than the label
    public var detail: String?
    /// a model of a server on the host's machine: a chat can run on it, and a role names its server in the account instead
    public var local: Bool?

    public init(id: String, label: String, detail: String? = nil, local: Bool? = nil) {
        self.id = id
        self.label = label
        self.detail = detail
        self.local = local
    }
}

/// A local model by its id alone (`lmstudio:qwen/qwen3-4b`, ADR 0120), for when its server is off and the host does not list it; nil for a model of the cloud.
func unlistedLocalModel(_ id: String) -> ChatOption.Value? {
    let parts = id.split(separator: ":", maxSplits: 1).map(String.init)
    guard parts.count == 2, let server = localServers.first(where: { $0.id == parts[0] }) else { return nil }
    return ChatOption.Value(id: id, label: parts[1].split(separator: "/").last.map(String.init) ?? parts[1], detail: server.title, efforts: [], local: true)
}

/// Whether a session runs on a model of its host's machine: such a one spends none of its account's limits.
public func runsOnLocalModel(_ options: [ChatOption]) -> Bool {
    options.first { $0.id == "model" }.flatMap { unlistedLocalModel($0.current) } != nil
}

/// Models with the title they go under: the ones of the host's machine first, since they are few and an agent's own list is long. One group with no title when none is local.
public func modelGroups<Model>(_ models: [Model], local: (Model) -> Bool, bundle: Bundle? = nil, locale: Locale = .current) -> [(title: String?, models: [Model])] {
    guard models.contains(where: local) else { return [(nil, models)] }
    let cloud = models.filter { local($0) == false }
    return [(Copy.chatComposerLocal(bundle: bundle, locale: locale), models.filter(local))] + (cloud.isEmpty ? [] : [(Copy.chatComposerCloud(bundle: bundle, locale: locale), cloud)])
}

/// The models of an offer. "Default" is left out: a role runs on a named model, and what the default is changes with the CLI.
public func modelOptions(_ offer: AgentOffer?, bundle: Bundle? = nil, locale: Locale = .current) -> [ModelOption] {
    guard let offer else { return [] }
    return composerMenu(offer.options, bundle: bundle, locale: locale).models.filter { $0.id != "default" }.map { choice in
        let version = choice.version.flatMap { $0.lowercased() == choice.label.lowercased() ? nil : $0 }
        return ModelOption(id: choice.id, label: choice.label, detail: choice.detail ?? version, local: choice.local ? true : nil)
    }
}

/// The models by family ("Opus", "GPT-Luna": the name without its version), in the order the provider first names each, the newest of a family first.
public func modelFamilies(_ models: [ModelOption]) -> [[ModelOption]] {
    let version = #/[0-9]+(?:\.[0-9]+)*/#
    func family(_ model: ModelOption) -> String { model.label.replacing(version, with: "").split { $0 == " " || $0 == "-" }.joined(separator: " ").lowercased() }
    func newer(_ one: ModelOption, _ other: ModelOption) -> Bool {
        let (a, b) = (one.label.firstMatch(of: version).map { String($0.output) } ?? "", other.label.firstMatch(of: version).map { String($0.output) } ?? "")
        return a.compare(b, options: .numeric) == .orderedDescending
    }
    var names: [String] = []
    for name in models.map(family) where names.contains(name) == false { names.append(name) }
    return names.map { name in models.filter { family($0) == name }.sorted(by: newer) }
}

/// An Antigravity model family: the host lists each family once per level of reasoning (`gemini-4-argon-low`, `-medium`, `-high`), and the level is
/// part of the model's id. The picker lists the family and lets the reasoning row choose the level, so what is written is still the full id.
public struct AgyFamily: Equatable, Identifiable {
    public var id: String
    public var label: String
    /// the levels the family has, lowest to highest (the host lists them in any order, and the segments read left to right)
    public var levels: [String]
}

/// `gemini-4-argon-high` is the family `gemini-4-argon` at `high`; an id that does not end in a level is a family with none.
public func splitAgyID(_ id: String) -> (family: String, level: String?) {
    for level in roleEfforts where id.hasSuffix("-" + level) { return (String(id.dropLast(level.count + 1)), level) }
    return (id, nil)
}

/// The families of the models the host listed for Antigravity, in the order they first appear, each with its levels from low to high.
public func agyFamilies(_ models: [ModelOption]) -> [AgyFamily] {
    var families: [AgyFamily] = []
    for model in models {
        let (family, level) = splitAgyID(model.id)
        var label = model.label
        // "Gemini 4 Argon (High)": the level is the reasoning row's, not the family's name
        if level != nil, label.hasSuffix(")"), let open = label.range(of: " (", options: .backwards) { label = String(label[..<open.lowerBound]) }
        if let index = families.firstIndex(where: { $0.id == family }) {
            if let level, families[index].levels.contains(level) == false { families[index].levels.append(level) }
        } else {
            families.append(AgyFamily(id: family, label: label, levels: level.map { [$0] } ?? []))
        }
    }
    // the segments run low to high whatever order the host listed them in
    return families.map { family in
        var sorted = family
        sorted.levels.sort { (roleEfforts.firstIndex(of: $0) ?? 0) < (roleEfforts.firstIndex(of: $1) ?? 0) }
        return sorted
    }
}

/// The id to write for a family: at the level the role had when the family has it, else the middle one, else the first; a family with no levels is
/// its own id.
public func agyModelID(_ family: AgyFamily, keeping level: String?) -> String {
    guard family.levels.isEmpty == false else { return family.id }
    let chosen = level.flatMap { family.levels.contains($0) ? $0 : nil } ?? (family.levels.contains("medium") ? "medium" : family.levels[0])
    return family.id + "-" + chosen
}

/// The chat agent whose offer lists a harness's models: the first one of that harness whose binary was found.
public func chatAgent(forHarness harness: String, among agents: [ChatAgent]) -> String? {
    agents.first { $0.harness == harness && $0.found }?.name
}

/// A level of a role's reasoning: "" is the CLI's own.
public struct EffortStep: Equatable {
    public var id: String
    public var label: String
    public var detail: String
}

public func effortSteps(bundle: Bundle? = nil, locale: Locale = .current) -> [EffortStep] {
    [
        EffortStep(id: "", label: Copy.chatEffortDefault(bundle: bundle, locale: locale), detail: Copy.chatEffortDetailDefault(bundle: bundle, locale: locale)),
        EffortStep(id: "low", label: Copy.chatEffortLow(bundle: bundle, locale: locale), detail: Copy.chatEffortDetailLow(bundle: bundle, locale: locale)),
        EffortStep(id: "medium", label: Copy.chatEffortMedium(bundle: bundle, locale: locale), detail: Copy.chatEffortStepMedium(bundle: bundle, locale: locale)),
        EffortStep(id: "high", label: Copy.chatEffortHigh(bundle: bundle, locale: locale), detail: Copy.chatEffortStepHigh(bundle: bundle, locale: locale)),
        EffortStep(id: "xhigh", label: Copy.chatEffortExtraHigh(bundle: bundle, locale: locale), detail: Copy.chatEffortStepExtraHigh(bundle: bundle, locale: locale)),
        EffortStep(id: "max", label: Copy.chatEffortMax(bundle: bundle, locale: locale), detail: Copy.chatEffortStepMax(bundle: bundle, locale: locale)),
    ]
}
