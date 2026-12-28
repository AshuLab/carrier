import Foundation
import Testing

@testable import CarrierCore

// What a person reads for a text that carries a code (docs/adr/0055): the copy of a known code in the language of the bundle and locale, and the words
// Node sent for an unknown code, no code, or a text stored before the codes. The words are English, so these tests render with `Copy.bundle`.

private let en = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))
private let es = (bundle: Copy.bundle("es"), locale: Locale(identifier: "es_AR"))

// MARK: Copy.text

@Test func aCodeWithACountSaysItsPluralAndTheArgumentsGoInTheOrderOfTheKey() {
    func dirty(_ count: TextParam, _ language: (bundle: Bundle, locale: Locale)) -> String? {
        Copy.text("workspace.dirty", ["branch": "main", "count": count], bundle: language.bundle, locale: language.locale)
    }
    #expect(dirty(1, en) == "The folder has 1 uncommitted file, so its branch was not changed to main. Save the work and try again.")
    #expect(dirty(2, en) == "The folder has 2 uncommitted files, so its branch was not changed to main. Save the work and try again.")
    #expect(dirty(1, es) == "La carpeta tiene 1 archivo sin confirmar, así que su rama no se cambió a main. Guarda el trabajo e inténtalo de nuevo.")
    #expect(dirty(2, es) == "La carpeta tiene 2 archivos sin confirmar, así que su rama no se cambió a main. Guarda el trabajo e inténtalo de nuevo.")
    // a key whose arguments are a string, a number and a string, in the order the English sentence first names them
    #expect(Copy.text("epic.stop.retriesExhausted", ["stage": "review", "attempts": 3, "failure": "no verdict", "idle": 0], bundle: en.bundle, locale: en.locale) == "ran out of review retries (3 attempts): no verdict")
}

@Test func paramsThatDoNotFitTheKeyGiveNothingAndDoNotCrash() {
    // lacks one the key takes
    #expect(Copy.text("account.taken", [:], bundle: en.bundle, locale: en.locale) == nil)
    #expect(Copy.text("account.inUse", ["name": "work"], bundle: en.bundle, locale: en.locale) == nil)
    // a fraction where the key takes a string, and a string or a fraction where it takes a number
    #expect(Copy.text("account.taken", ["name": .number(1.5)], bundle: en.bundle, locale: en.locale) == nil)
    #expect(Copy.text("workspace.dirty", ["branch": "main", "count": "two"], bundle: en.bundle, locale: en.locale) == nil)
    #expect(Copy.text("workspace.dirty", ["branch": "main", "count": .number(1.5)], bundle: en.bundle, locale: en.locale) == nil)
    // a param the key does not take is not a reason to hide the copy (a golden code lists params that its sentence already says)
    #expect(Copy.text("account.taken", ["name": "work", "extra": "x"], bundle: en.bundle, locale: en.locale) == "There is already an account named work.")
}

// the params as `src/orchestration/engine.ts` writes them: issues, pull requests and counts are numbers there, whatever the shape says
private let engineStops: [String: [String: TextParam]] = [
    "epic.stop.agentNeedsHuman": ["reason": "r"],
    "epic.stop.auth": ["profile": "forge", "detail": ""],
    "epic.stop.authProfileRemoved": ["profile": "forge"],
    "epic.stop.branchInProjectFolder": ["branch": "b", "folder": "/f"],
    "epic.stop.engineError": ["detail": "d"],
    "epic.stop.headChangedRepeatedly": ["pr": 4321, "times": 3],
    "epic.stop.leadCannotConclude": ["reason": "r"],
    "epic.stop.leadLimit": ["limit": 2, "blockers": "x"],
    "epic.stop.noRoute": ["stage": "triage"],
    "epic.stop.pullRequestHeadMismatch": ["pr": 4321, "found": "abc", "reported": "def"],
    "epic.stop.pullRequestMissing": ["pr": 4321],
    "epic.stop.pullRequestNotLinked": ["pr": 4321, "issue": 1234],
    "epic.stop.pullRequestNotOpen": ["pr": 4321],
    "epic.stop.retriesExhausted": ["stage": "review", "attempts": 3, "failure": "f", "idle": 0],
    "epic.stop.reviewLimit": ["round": 4321, "cap": 5],
    "epic.stop.reviewersFailed": ["round": 4321, "detail": "d"],
    "epic.stop.reviewersNotAgreed": ["round": 4321, "detail": "d"],
    "epic.stop.skillMissing": ["skill": "s", "key": "ship", "role": "author", "harness": "claude"],
    "epic.stop.timeout": ["stage": "ship", "limit": "2 h"],
    "epic.stop.triageHuman": ["label": "solve:triage"],
    "epic.stop.usageLimit": ["cause": "quota", "runs": 1, "issue": 1234],
    "epic.stop.usageLimitWakeRefused": ["cause": "quota", "runs": 1, "stage": "ship", "option": "o", "role": "author", "flag": "--author o", "repo": "acme/web", "issue": 4321, "detail": "d", "ranOut": "x", "why": "w"],
    "epic.stop.workspacePrepare": ["error": "e"],
    "epic.stop.worktreeListFailed": ["repo": "acme/web", "attempts": 4, "error": "e"],
    "epic.stop.worktreeNotFound": ["branch": "b", "repo": "acme/web"],
]

@Test func everyStopOfTheEngineHasItsWordsInBothLanguages() {
    #expect(Set(engineStops.keys) == Set(textShapes.keys.filter { $0.hasPrefix("epic.stop.") }))
    for language in [en, es] {
        for (code, params) in engineStops {
            let words = Copy.text(code, params, bundle: language.bundle, locale: language.locale)
            #expect(words != nil, "\(code)")
            #expect(words?.contains("4,321") != true && words?.contains("4.321") != true, "\(code)")
        }
    }
    #expect(Copy.text("epic.stop.pullRequestNotOpen", ["pr": 4321], bundle: es.bundle, locale: es.locale)?.contains("#4321") == true)
}

// MARK: each place

@Test func aProvidersProblemShowsTheCopyOfItsCodeAndTheWordsOtherwise() throws {
    func problem(_ extra: String) throws -> HostProviders.Problem {
        try JSONDecoder().decode(HostProviders.Problem.self, from: Data(#"{"path":"/x/providers.json","message":"words"\#(extra)}"#.utf8))
    }
    let known = try problem(#","code":"providers.invalid","params":{"path":"/x/providers.json"}"#)
    #expect(known.shown(bundle: es.bundle, locale: es.locale) == "El archivo de proveedores /x/providers.json no es válido")
    #expect(try problem(#","code":"providers.noSuchCode","params":{}"#).shown(bundle: es.bundle, locale: es.locale) == "/x/providers.json: words")
    #expect(try problem("").shown(bundle: es.bundle, locale: es.locale) == "/x/providers.json: words")
}

@Test func aUsageMessageShowsTheCopyOfItsCodeAndTheWordsOtherwise() throws {
    func quota(_ extra: String) throws -> UsageQuota {
        try JSONDecoder().decode(UsageQuota.self, from: Data(#"{"account":"claude","provider":"claude","status":"unavailable","message":"words"\#(extra)}"#.utf8))
    }
    #expect(try quota(#","messageCode":"usage.probe.claudeCredentialsEmpty","messageParams":{}"#).shownMessage(bundle: es.bundle, locale: es.locale) == "las credenciales de Claude no contienen ningún inicio de sesión")
    #expect(try quota(#","messageCode":"usage.noSuchCode""#).shownMessage(bundle: es.bundle, locale: es.locale) == "words")
    #expect(try quota("").shownMessage(bundle: es.bundle, locale: es.locale) == "words")
}


@Test func aStopReasonNamesTheStageAsTheTimelineDoes() throws {
    var epic = try #require(try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot-old-engine.json"))).epics.first)
    (epic.needsHumanKind, epic.needsHumanReason, epic.needsHumanCode) = ("retries_exhausted", "ran out of ship retries", "epic.stop.retriesExhausted")
    epic.needsHumanParams = ["stage": "ship", "attempts": 3, "failure": "f", "idle": 0]
    #expect(epic.shownNeedsHumanReason(bundle: es.bundle, locale: es.locale) == "se agotaron los reintentos de construcción (3 intentos): f")
}
