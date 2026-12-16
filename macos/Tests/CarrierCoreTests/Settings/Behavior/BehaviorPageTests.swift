import Foundation
import Testing
@testable import CarrierCore

@Test func theBehaviorPageHasFourGroupsWithTheirTitlesDescriptionsAndKeys() {
    let listed = behaviorGroups(bundle: english.bundle, locale: english.locale).map { group in
        [group.title] + group.rows.map { "\($0.key) | \($0.title) | \($0.detail)" }
    }
    #expect(listed == [
        ["Pace",
         "pollIntervalMinutes | Look for epics marked ready every | A new epic waits at most this long to start",
         "maxConcurrentEpics | Epics running at once | Lowering it never stops one that is already running"],
        ["When something goes wrong",
         "maxReviews | Review rounds before asking you | A round counts once, however many reviewers it has. Then the epic waits for you",
         "maxLeadRounds | Lead reviewer rounds before asking you | The lead reviewer and the author, one exchange at a time, apart from review rounds. Then the epic waits for you",
         "maxExecutionRetries | Retries after a technical failure | Fleet runs the agent again, up to this many times",
         "maxExecutionHours | Time per agent run | A run that takes longer is stopped"],
        ["Housekeeping",
         "finishedWindowDays | Show finished epics for | Merged and cancelled epics stay in the list this long",
         "githubCallTimeoutSeconds | GitHub call timeout | How long a call to GitHub may take. Applies the next time Fleet starts",
         "logLevel | Log level | How much Fleet writes to its log"],
        ["Files",
         "carrierFolder | Carrier folder | Where Carrier keeps its config, clones and logs",
         "logs | Logs | What Fleet wrote while it ran",
         "startLog | Start log | What the app saw the last time it started Fleet"],
    ])
}

/// The page as the view asks for it; the path of every Files row exists unless `exists` says otherwise.
private func files(exists: @escaping (String) -> Bool, folder: String = "/h/.carrier") -> [EngineFile] {
    behaviorGroups(folder: folder, home: "/h", exists: exists, bundle: english.bundle, locale: english.locale).last?.rows.compactMap {
        if case .file(let file) = $0.control { file } else { nil }
    } ?? []
}

@Test func filesShowThreeRowsWithTheirPathsInThePersonsWordsAndTheButtonEachOneHas() {
    let rows = files(exists: { _ in true })
    #expect(rows.map(\.shown) == ["~/.carrier", "~/.carrier/engine/logs", "~/.carrier/engine/logs/app-start.log"])
    #expect(rows.map(\.path) == ["/h/.carrier", "/h/.carrier/engine/logs", "/h/.carrier/engine/logs/app-start.log"])
    #expect(rows.map { $0.buttonTitle(bundle: english.bundle, locale: english.locale) } == ["Reveal", "Reveal", "Open"])
    #expect(rows.map(\.exists) == [true, true, true])
}

@Test func aFileThatDoesNotExistYetHasItsButtonDisabledAndSaysSo() {
    let rows = files(exists: { $0 == "/h/.carrier" })
    #expect(rows.map(\.exists) == [true, false, false])
    #expect(rows.map { $0.buttonTitle(bundle: english.bundle, locale: english.locale) } == ["Reveal", "Not created yet", "Not created yet"])
}

@Test func aCarrierFolderOutsideTheHomeFolderIsShownWhole() {
    #expect(files(exists: { _ in false }, folder: "/data/carrier").map(\.shown) == ["/data/carrier", "/data/carrier/engine/logs", "/data/carrier/engine/logs/app-start.log"])
}

@Test func everyKeyOfTheEngineConfigAppearsExactlyOnce() {
    let keys = Mirror(reflecting: EngineConfig()).children.compactMap(\.label)
    #expect(keys.count == 9)
    // the Files rows are buttons over paths, not values of the file
    let values = behaviorGroups(bundle: english.bundle, locale: english.locale).flatMap(\.rows).filter { if case .file = $0.control { false } else { true } }
    #expect(values.map(\.key).sorted() == keys.sorted())
}

@Test func leadRoundsIsReadFromTheFileCheckedLikeReviewRoundsAndTheLeadIsOnlyThereWhenTheFileHasOne() {
    let file = settings(#"{"limits":{"maxLeadRounds":5},"agents":{"leadReviewer":{"profile":"p"}}}"#)
    #expect(EngineConfig(file: file).maxLeadRounds == 5 && EngineConfig().maxLeadRounds == 3)
    #expect(file.hasLeadReviewer)
    #expect(settings(#"{"agents":{"author":{}}}"#).hasLeadReviewer == false)
    var config = EngineConfig()
    config.maxLeadRounds = 0
    #expect(Array(config.problems(bundle: english.bundle, locale: english.locale).keys) == ["maxLeadRounds"])
}
