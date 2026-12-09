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

@Test func anAccountNobodyNamesIsNotUsedAndAHostThatCouldNotReadTheFilesNamesNobody() throws {
    let named = try reply(#"{"accounts":[{"name":"claude-work","harness":"claude","found":true,"state":"ready","uses":["Reviewer in acme/web","Failover of Author"]}],"unadded":[],"servers":[]}"#)
    let work = try #require(providersPage(named).tools[0].accounts.first)
    #expect(work.usedBy(bundle: english.bundle, locale: english.locale) == "Used by Reviewer in acme/web, Failover of Author")
    let unused = try reply(#"{"accounts":[{"name":"claude","harness":"claude","found":true,"state":"ready","uses":[]}],"unadded":[],"servers":[]}"#)
    #expect(providersPage(unused).tools[0].accounts.allSatisfy { $0.uses.isEmpty && $0.usedBy(bundle: english.bundle, locale: english.locale) == "Not used yet" })
    // `uses` left out: the host could not read engine.json or sessions.json
    let unknown = try reply(#"{"accounts":[{"name":"claude","harness":"claude","found":true,"state":"ready"}],"unadded":[],"servers":[]}"#)
    #expect(providersPage(unknown).tools[0].accounts.allSatisfy { $0.uses.isEmpty })
}

@Test func theGoldenReplyBecomesToolsWithStateVersionAndPath() throws {
    let page = providersPage(try reply())
    #expect(page.tools.map(\.id) == ["claude", "codex", "agy"])
    let claude = page.tools[0]
    #expect(claude.title == "Claude Code" && claude.status == .ready && claude.status.text(bundle: english.bundle, locale: english.locale) == "Signed in")
    #expect(claude.version == "2.1.3 (Claude Code)" && claude.path == "/opt/homebrew/bin/claude")
    #expect(claude.accounts.map(\.title) == ["claude", "Work"])
    #expect(claude.accounts.map(\.state) == [.ready, .signedOut])
    #expect(claude.accounts[1].configDir == "/Users/demo/.claude-work")
    // codex answers no version, and its state is a probe that did not answer
    #expect(page.tools[1].status == .unknown && page.tools[1].version == nil && page.tools[1].path == "/opt/homebrew/bin/codex")
    // the account's own binary reaches Sign in and Update
    #expect(claude.command == nil && claude.accounts[1].command == nil)
    #expect(page.tools[1].command == "/opt/homebrew/bin/codex" && page.tools[1].accounts[0].command == "/opt/homebrew/bin/codex")
}

@Test func aHarnessFoundWithNoAccountIsFoundNotAdded() throws {
    let agy = try #require(providersPage(try reply()).tools.last)
    #expect(agy.id == "agy" && agy.status == .foundNotAdded && agy.accounts.isEmpty)
    #expect(agy.version == "1.4.0" && agy.path == "/Users/demo/.local/bin/agy")
}

@Test func aToolWithNothingIsNotInstalledAndAToolOfOnlySignedOutAccountsIsSignedOut() throws {
    let none = try reply(#"{"accounts":[{"name":"claude","harness":"claude","found":false,"state":"missing"}],"unadded":[],"servers":[]}"#)
    let page = providersPage(none)
    #expect(page.tools.map(\.status) == [.missing, .missing, .missing])
    let out = try reply(#"{"accounts":[{"name":"claude","harness":"claude","found":true,"path":"/bin/claude","state":"signedOut"}],"unadded":[],"servers":[]}"#)
    #expect(providersPage(out).tools[0].status == .signedOut)
}

@Test func theLocalServersShowTheirModelsOrThatTheyAreNotRunning() throws {
    let servers = providersPage(try reply()).servers
    #expect(servers.map(\.title) == ["LM Studio", "Ollama"])
    #expect(servers[0].running == false && servers[0].status(bundle: english.bundle, locale: english.locale) == "Not running" && servers[0].models.isEmpty)
    #expect(servers[1].status(bundle: english.bundle, locale: english.locale) == "Running · 2 models" && servers[1].models == ["qwen3:8b", "llama3.2:3b"])
    // a server the host did not list is not running
    let bare = providersPage(try reply(#"{"accounts":[],"unadded":[],"servers":[]}"#))
    #expect(bare.servers.allSatisfy { $0.running == false })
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
    #expect(ProvidersOutcome.failed("The sessions service is not answering").note(bundle: english.bundle, locale: english.locale) == "The sessions service could not list the AI tools: The sessions service is not answering")
    #expect(ProvidersOutcome.unasked.note(bundle: english.bundle, locale: english.locale)?.isEmpty == false)
    let problem = try reply(#"{"accounts":[],"unadded":[],"servers":[],"problem":{"path":"/h/providers.json","message":"providers.claude.harness: Invalid option"}}"#)
    #expect(ProvidersOutcome.reply(problem).note(bundle: english.bundle, locale: english.locale)?.contains("providers.claude.harness: Invalid option") == true)
    #expect(ProvidersOutcome.reply(try reply()).note(bundle: english.bundle, locale: english.locale) == nil)
}
