import Foundation
import Testing
@testable import CarrierCore

// The accounts and models the Roles page's picker lists.

private func reply(_ accounts: [(String, String, String)]) throws -> HostProviders {
    let rows = accounts.map { #"{"name":"\#($0.0)","harness":"\#($0.1)","found":true,"state":"\#($0.2)"}"# }.joined(separator: ",")
    return try JSONDecoder().decode(HostProviders.self, from: Data(#"{"fileExists":true,"accounts":[\#(rows)],"unadded":[],"servers":[]}"#.utf8))
}

private let icons = ["pro": "claude", "teams": "claude", "codex": "codex", "agy": "antigravity"]

@Test func onlyTheAccountsThatAreReadyAreOfferedAndTheOneARoleNamesStays() throws {
    let host = try reply([("pro", "claude", "ready"), ("teams", "claude", "signedOut"), ("codex", "codex", "ready"), ("opencode", "opencode", "ready")])
    // OpenCode only chats: Fleet has no runner for it
    #expect(pickerAccounts(host, declared: ["pro", "teams", "codex"], icons: icons, current: []).map(\.name) == ["pro", "codex"])
    let kept = pickerAccounts(host, declared: [], icons: icons, current: ["teams", "gone"])
    #expect(kept.map(\.name) == ["pro", "codex", "teams", "gone"])
    #expect(kept.map(\.ready) == [true, true, false, false])
    #expect(kept[2].harness == "claude" && kept[2].icon == "claude")
}

@Test func withNoAnswerFromTheHostEveryDeclaredAccountIsOfferedWithItsHarnessFromItsIcon() {
    let accounts = pickerAccounts(nil, declared: ["pro", "agy"], icons: icons, current: [])
    #expect(accounts.map(\.name) == ["pro", "agy"] && accounts.allSatisfy(\.ready))
    #expect(accounts.map(\.harness) == ["claude", "agy"])
}

@Test func theModelsOfTheMachineGoUnderATitleOfTheirOwn() throws {
    let option = try JSONDecoder().decode(ChatOption.self, from: Data(#"{"id":"model","label":"Model","current":"opus","values":[{"id":"opus","label":"Opus"},{"id":"lmstudio:qwen","label":"qwen","detail":"LM Studio","efforts":[],"local":true}]}"#.utf8))
    let models = modelOptions(AgentOffer(options: [option]), bundle: english.bundle, locale: english.locale)
    let groups = modelGroups(models, local: { $0.local == true }, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["On this machine", "In the cloud"])
    #expect(groups.map { $0.models.map(\.id) } == [["lmstudio:qwen"], ["opus"]])
    #expect(modelGroups([models[0]], local: { $0.local == true }).map(\.title) == [nil])
    #expect(modelGroups([models[1]], local: { $0.local == true }).count == 1)
}

@Test func theModelsOfAnOfferLeaveOutDefaultAndSayMoreOnlyWhenTheyHaveMoreToSay() {
    let offer = AgentOffer(options: [
        ChatOption(id: "model", label: "Model", values: [
            ChatOption.Value(id: "default", label: "Default (recommended)", detail: "Sonnet 5.5", version: nil),
            ChatOption.Value(id: "opus", label: "Opus 5.5", detail: nil, version: "claude-opus-5-5"),
            ChatOption.Value(id: "sonnet", label: "Sonnet", detail: nil, version: "sonnet"),
        ], current: "default"),
    ])
    let models = modelOptions(offer, bundle: english.bundle, locale: english.locale)
    #expect(models.map(\.id) == ["opus", "sonnet"])
    #expect(models.map(\.detail) == ["claude-opus-5-5", nil])
    #expect(modelOptions(nil, bundle: english.bundle, locale: english.locale).isEmpty)
}

@Test func theAgentThatListsAHarnessesModelsIsTheFirstOfItThatWasFound() {
    let agents = [ChatAgent(name: "a", harness: "codex", found: false), ChatAgent(name: "b", harness: "codex", found: true), ChatAgent(name: "c", harness: "claude", found: true)]
    #expect(chatAgent(forHarness: "codex", among: agents) == "b" && chatAgent(forHarness: "claude", among: agents) == "c")
    #expect(chatAgent(forHarness: "agy", among: agents) == nil)
}

@Test func antigravityModelsAreListedByFamilyAndTheLevelChoosesTheId() {
    // the models as the host listed them (the host parses `agy models`: src/sessions/harness-models.test.ts)
    let models = [
        ("gemini-4-argon-high", "Gemini 4 Argon (High)"), ("gemini-4-argon-low", "Gemini 4 Argon (Low)"), ("gemini-4-argon-medium", "Gemini 4 Argon (Medium)"),
        ("gemini-4-hydrogen-xhigh", "Gemini 4 Hydrogen (XHigh)"), ("gpt-oss-120b-medium", "GPT-OSS 120B (Medium)"), ("plain", "Plain"),
    ].map { ModelOption(id: $0.0, label: $0.1) }
    let families = agyFamilies(models)
    #expect(families.map(\.id) == ["gemini-4-argon", "gemini-4-hydrogen", "gpt-oss-120b", "plain"])
    #expect(families.map(\.label) == ["Gemini 4 Argon", "Gemini 4 Hydrogen", "GPT-OSS 120B", "Plain"])
    #expect(families[0].levels == ["low", "medium", "high"] && families[3].levels.isEmpty)
    #expect(splitAgyID("gemini-4-argon-high") == (family: "gemini-4-argon", level: "high") && splitAgyID("plain").level == nil)
    // the level it had stays when the new family has it; else the middle one; a family with no levels is its own id
    #expect(agyModelID(families[0], keeping: "high") == "gemini-4-argon-high")
    #expect(agyModelID(families[1], keeping: "low") == "gemini-4-hydrogen-xhigh")
    #expect(agyModelID(families[0], keeping: nil) == "gemini-4-argon-medium" && agyModelID(families[3], keeping: "high") == "plain")
}

@Test func theModelsOfAProviderGoByFamilyTheNewestFirst() {
    func ids(_ labels: [String]) -> [[String]] { modelFamilies(labels.map { ModelOption(id: $0, label: $0) }).map { $0.map(\.label) } }
    #expect(ids(["Opus 5.6", "Sonnet 5.6", "Haiku 5.5", "Opus 5", "Opus 5.10", "Haiku 4.5", "Opus 5.5"]) == [["Opus 5.10", "Opus 5.6", "Opus 5.5", "Opus 5"], ["Sonnet 5.6"], ["Haiku 5.5", "Haiku 4.5"]])
    #expect(ids(["GPT-5.6-Luna", "GPT-6-Luna", "Gemini Neon"]) == [["GPT-6-Luna", "GPT-5.6-Luna"], ["Gemini Neon"]])
}

@Test func aSessionOnALocalModelIsToldByItsOptionAndItsTurnsNameTheModelAlone() {
    let on = { (model: String) in runsOnLocalModel([ChatOption(id: "model", label: "Model", values: [], current: model)]) }
    #expect(on("lmstudio:qwen/qwen3-4b") && on("ollama:qwen3:8b"))
    #expect(on("opus") == false && on("lmstudio/qwen") == false && runsOnLocalModel([]) == false)
    #expect(TurnSummary(model: "lmstudio:qwen/qwen3-4b").shortModel == "qwen3-4b")
    #expect(TurnSummary(model: "ollama:qwen3:8b").shortModel == "qwen3:8b")
}
