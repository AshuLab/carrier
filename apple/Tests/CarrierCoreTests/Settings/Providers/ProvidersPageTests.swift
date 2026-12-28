import Foundation
import Testing
@testable import CarrierCore

// The rows of the Providers page: the host's `providers` reply, which also says who uses each account.

private let golden = testPaths().fixtures.appendingPathComponent("chat-providers.json")

/// A reply from a host that has the file, unless the text says `fileExists` itself.
private func reply(_ json: String? = nil) throws -> HostProviders {
    let text = json.map { $0.contains("fileExists") ? $0 : $0.replacingOccurrences(of: "{\"accounts\"", with: "{\"fileExists\":true,\"accounts\"") }
    return try JSONDecoder().decode(HostProviders.self, from: text.map { Data($0.utf8) } ?? Data(contentsOf: golden))
}

@Test func theHostsWordsForAUseBecomeTheUseTheAppHasWordsFor() {
    #expect(AccountUse(words: "Author") == .role(.author) && AccountUse(words: "Lead reviewer") == .role(.leadReviewer))
    #expect(AccountUse(words: "Reviewer in acme/web") == .repoOverride(repo: "acme/web", role: .reviewer))
    #expect(AccountUse(words: "Failover of Author") == .failover(.author))
    #expect(AccountUse(words: "Chat agent work") == .chatAgent("work"))
    // what the app has no words of its own for stays as the host said it
    #expect(AccountUse(words: "Extra reviewer ux") == .words("Extra reviewer ux"))
    #expect(AccountUse(words: "Failover of extra reviewer ux").text(bundle: english.bundle, locale: english.locale) == "Failover of extra reviewer ux")
}

@Test func aUseIsSaidInThePersonsLanguage() {
    #expect(AccountUse.role(.leadReviewer).text(bundle: english.bundle, locale: english.locale) == "Lead reviewer")
    #expect(AccountUse.repoOverride(repo: "acme/web", role: .reviewer).text(bundle: english.bundle, locale: english.locale) == "Reviewer in acme/web")
    #expect(AccountUse.chatAgent("work").text(bundle: english.bundle, locale: english.locale) == "Chat agent work")
}

@Test func theTextGeneratorsGroupSaysWhichServersCanBeChosenAndWhichModelIsInUse() throws {
    // the golden reply: LM Studio does not answer, Ollama has two models, none chosen
    let none = providersPage(try reply())
    #expect(none.textGenerator == nil && none.generatorInUse(bundle: english.bundle, locale: english.locale) == nil)
    #expect(none.servers.map { $0.generatorNote(bundle: english.bundle, locale: english.locale) } == ["Not running", nil])
    #expect(none.servers[1].generatorModels == ["qwen3:8b", "llama3.2:3b"] && none.servers[1].generatorModel == nil)
    // a running server with no model says so and has nothing to choose
    let empty = providersPage(try reply(#"{"accounts":[],"unadded":[],"servers":[{"kind":"lmstudio","running":true,"models":[]}]}"#))
    #expect(empty.servers[0].generatorNote(bundle: english.bundle, locale: english.locale) == "No model loaded" && empty.servers[0].generatorModels.isEmpty)
    // the one the host reports is in use on its server, in words
    let chosen = providersPage(try reply(#"{"accounts":[],"unadded":[],"servers":[{"kind":"ollama","running":true,"models":["qwen3:8b"]},{"kind":"lmstudio","running":true,"models":["gemma"]}],"textGenerator":{"name":"ollama","kind":"ollama","model":"qwen3:8b"}}"#))
    #expect(chosen.generatorInUse(bundle: english.bundle, locale: english.locale) == "qwen3:8b on Ollama")
    #expect(chosen.servers.map(\.generatorModel) == [nil, "qwen3:8b"] && chosen.servers[0].generatorModel == nil)
    // a model the server no longer lists stays in its choices, so the row still shows what is in use
    let gone = providersPage(try reply(#"{"accounts":[],"unadded":[],"servers":[{"kind":"ollama","running":true,"models":["a"]}],"textGenerator":{"name":"local","kind":"ollama","model":"b"}}"#))
    #expect(gone.servers[1].generatorModels == ["a", "b"] && gone.generatorInUse(bundle: english.bundle, locale: english.locale) == "b on Ollama")
}

@Test func withoutAReplyThePageSaysWhyInWordsAndAProblemFileSaysWhichKey() throws {
    #expect(ProvidersOutcome.noHost.note(bundle: english.bundle, locale: english.locale)?.contains("not running") == true)
    #expect(ProvidersOutcome.failed("The sessions service is not answering").note(bundle: english.bundle, locale: english.locale) == "Could not list the providers: The sessions service is not answering")
    #expect(ProvidersOutcome.unasked.note(bundle: english.bundle, locale: english.locale)?.isEmpty == false)
    let problem = try reply(#"{"accounts":[],"unadded":[],"servers":[],"problem":{"path":"/h/providers.json","message":"providers.claude.harness: Invalid option"}}"#)
    #expect(ProvidersOutcome.reply(problem).note(bundle: english.bundle, locale: english.locale)?.contains("providers.claude.harness: Invalid option") == true)
    #expect(ProvidersOutcome.reply(try reply()).note(bundle: english.bundle, locale: english.locale) == nil)
}

@Test func anAgentKnownByItsCommandIsDrawnOnlyWhenItIsOnTheMacAndTheRestAreApart() throws {
    let page = providersPage(try reply(#"{"accounts":[],"unadded":[{"harness":"grok","path":"/bin/grok"}],"servers":[]}"#))
    #expect(page.tools.map(\.id) == ["claude", "codex", "agy", "opencode", "copilot", "kilo", "goose", "qwen", "grok"])
    #expect(page.tools.last?.status == .foundNotAdded && page.tools.last?.title == "Grok")
    #expect(page.others.first?.title == "Cursor" && page.others.contains { ["grok", "acp"].contains($0.id) } == false)
    #expect(knowsUpdate("claude") && knowsUpdate("grok") == false && agentName("cursor-agent") == "Cursor")
}

@Test func everyAgentSaysHowItIsInstalledAndTheFilterFindsTheOnesThatAreNotHere() throws {
    for harness in harnesses where harness.id != "acp" { #expect(agentInstall(harness.id)?.page.scheme == "https", Comment(rawValue: harness.id)) }
    #expect(agentInstall("acp") == nil && agentInstall("amp-acp")?.command == nil)
    let page = providersPage(try reply(#"{"accounts":[],"unadded":[],"servers":[]}"#))
    #expect(providersDirectory(page, quotas: [], filter: "curs", now: 0).others.map(\.id) == ["cursor-agent"])
}
