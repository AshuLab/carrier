import AppKit
import Foundation
import Testing
@testable import CarrierCore

// The icon, color and label of an account: read from providers.json (a value the engine would refuse reads as absent), edited with the other
// fields of the account and written back, or removed when emptied.

private let file = Data(#"""
{"providers":{
  "claude":{"harness":"claude"},
  "claude-pro":{"harness":"claude","label":" Pro ","color":"orange","icon":"bolt"},
  "claude-teams":{"harness":"claude","label":"Teams","color":"blue","icon":"people","launchArgs":["--chrome"]},
  "odd":{"harness":"codex","label":"far too long a label","color":"mauve","icon":"banana"}
}}
"""#.utf8)

@Test func theIdentityOfAnAccountIsReadFromWhatTheHostSaysAndAValueTheAppDoesNotKnowReadsAsNone() {
    #expect(ProviderIdentity(icon: "bolt", color: "orange", label: " Pro ") == ProviderIdentity(icon: .bolt, color: .orange, label: "Pro"))
    #expect(ProviderIdentity(icon: "banana", color: "mauve", label: "far too long a label") == .none)
    #expect(ProviderIdentity(icon: nil as String?, color: nil as String?, label: "  ") == .none)
    // the account object of a providers.json the editor reads is read the same way
    #expect(ProviderIdentity(account: ["icon": "people", "color": "blue", "label": "Teams", "launchArgs": ["--chrome"]]) == ProviderIdentity(icon: .people, color: .blue, label: "Teams"))
}

@Test func everyColorAndIconOfTheSchemaIsKnownAndOnlyLetterHasNoSymbol() {
    #expect(AccountColor.allCases.map(\.rawValue) == ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "mint", "cyan", "indigo", "brown", "gray"])
    #expect(AccountIcon.allCases.map(\.rawValue) == [
        "bolt", "star", "briefcase", "person", "people", "code", "flask", "leaf", "moon", "heart", "cube", "letter",
        "flame", "sparkles", "paperplane", "globe", "shield", "key", "house", "book", "hammer", "cloud", "bell",
    ])
    #expect(AccountIcon.allCases.filter { $0.symbol == nil } == [.letter])
}

@Test func theEditorStartsFromTheLabelIconAndColorTheFileHas() throws {
    let draft = try #require(accountDraft(named: "claude-teams", in: file))
    #expect(draft.label == "Teams" && draft.icon == .people && draft.color == .blue)
}

@Test func aLabelLongerThanTheLimitOrOfSeveralLinesIsRefusedByItsKey() {
    var draft = AccountDraft()
    draft.label = String(repeating: "x", count: ProviderIdentity.labelLimit)
    #expect(draftProblems(draft, harness: "claude")["label"] == nil)
    draft.label += "x"
    #expect(draftProblems(draft, harness: "claude")["label"] != nil)
    draft.label = "a\nb"
    #expect(draftProblems(draft, harness: "claude")["label"] != nil)
}

@Test func theLaterIconsAndColorsAreOfferedOnlyToAHostThatKnowsThem() {
    #expect(AccountIcon.offered(palette: false) == [.bolt, .star, .briefcase, .person, .people, .code, .flask, .leaf, .moon, .heart, .cube, .letter])
    #expect(AccountColor.offered(palette: false) == [.red, .orange, .yellow, .green, .teal, .blue, .purple, .pink])
    #expect(AccountIcon.offered(palette: true) == AccountIcon.allCases && AccountColor.offered(palette: true) == AccountColor.allCases)
    // every glyph is a symbol this system has; only the letter has none
    #expect(AccountIcon.allCases.filter { $0.symbol == nil } == [.letter])
    #expect(AccountIcon.allCases.compactMap(\.symbol).allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })
    // a later value the host says is read, so a session drawn from it shows it
    #expect(ProviderIdentity(icon: "flame", color: "indigo", label: nil) == ProviderIdentity(icon: .flame, color: .indigo))
}

@Test func anAccountIsNamedShortByItsLabelElseItsDisplayNameElseItsOwnName() {
    let offers = HostOffers(
        agents: [ChatAgent(name: "claude-pro", harness: "claude", found: true, account: "claude-pro"), ChatAgent(name: "work", harness: "codex", found: true, account: "codex-work")],
        accounts: [
            "claude-pro": HostAccount(harness: "claude", displayName: "Claude Pro account", identity: ProviderIdentity(label: "Pro")),
            "codex-work": HostAccount(harness: "codex", displayName: "Codex at work", identity: ProviderIdentity(icon: .bolt)),
        ])
    #expect(offers.shortName(of: "claude-pro") == "Pro")
    // an agent is named as the account it runs on, and the account a person gave a name to is named by it
    #expect(offers.shortName(of: "work") == "Codex at work" && offers.shortName(of: "codex-work") == "Codex at work")
    #expect(offers.shortName(of: "gemini") == "gemini")
}

@Test func theMarkOfAnAccountIsItsGlyphItsLetterOrItsToolsMarkInItsColor() {
    let offers = HostOffers(
        agents: [ChatAgent(name: "claude-pro", harness: "claude", found: true, account: "claude-pro")],
        accounts: ["claude-pro": HostAccount(harness: "claude", identity: ProviderIdentity(icon: .bolt, color: .orange, label: "Pro")), "teams": HostAccount(harness: "claude", identity: ProviderIdentity(icon: .letter, color: .blue))])
    #expect(offers.markLook(of: "claude-pro") == AccountMarkLook(symbol: "bolt", initials: "", tool: "claude", color: .orange))
    let letter = offers.markLook(of: "teams")
    #expect(letter.symbol == nil && letter.initials == "T" && letter.color == .blue)
    // an account with no icon wears its tool's mark: the one asked for when given, else the agent's harness
    #expect(offers.markLook(of: "acct", icon: "codex") == AccountMarkLook(symbol: nil, initials: "", tool: "codex", color: nil))
    #expect(accountMarkLook(of: "acct", identity: .none, tool: "codex") == AccountMarkLook(symbol: nil, initials: "", tool: "codex", color: nil))
}
