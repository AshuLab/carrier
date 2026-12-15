import Foundation
import Testing
@testable import CarrierCore

private func object(_ data: Data?) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: data ?? Data())) as? [String: Any] ?? [:]
}

@Test func aFileWithoutTheValuesReadsAsTheEnginesDefaults() {
    #expect(EngineConfig(file: settings("{}")) == EngineConfig())
}

@Test func theValuesInTheFileAreRead() {
    let config = EngineConfig(file: settings(#"{"pollIntervalMinutes":0.5,"logLevel":"debug","limits":{"maxConcurrentEpics":2,"maxExecutionHours":"unlimited"}}"#))
    #expect(config.pollIntervalMinutes == 0.5 && config.logLevel == "debug" && config.maxConcurrentEpics == 2)
    #expect(config.maxExecutionHours == nil && config.maxReviews == 5)
}

@Test func whatTheEngineWouldRefuseIsNamed() {
    var config = EngineConfig()
    #expect(config.problems(bundle: english.bundle, locale: english.locale).isEmpty)
    config.pollIntervalMinutes = 0
    config.logLevel = "loud"
    config.maxConcurrentEpics = 0
    config.maxReviews = 0
    config.maxLeadRounds = 0
    config.maxExecutionRetries = -1
    config.maxExecutionHours = 0
    config.githubCallTimeoutSeconds = 0
    config.finishedWindowDays = 0
    #expect(Set(config.problems(bundle: english.bundle, locale: english.locale).keys) == ["pollIntervalMinutes", "logLevel", "maxConcurrentEpics", "maxReviews", "maxLeadRounds", "maxExecutionRetries", "maxExecutionHours", "githubCallTimeoutSeconds", "finishedWindowDays"])
    config.maxExecutionRetries = 0
    config.maxExecutionHours = nil
    #expect(config.problems(bundle: english.bundle, locale: english.locale)["maxExecutionRetries"] == nil && config.problems(bundle: english.bundle, locale: english.locale)["maxExecutionHours"] == nil)
}

@Test func theFinishedWindowDefaultsTo15AndIsReadFromTheFile() {
    #expect(EngineConfig().finishedWindowDays == 15)
    #expect(EngineConfig(file: settings("{}")).finishedWindowDays == 15)
    #expect(EngineConfig(file: settings(#"{"finishedWindowDays":7}"#)).finishedWindowDays == 7)
}

@Test func theFinishedWindowTakesWholeDaysFrom1To30() {
    var config = EngineConfig()
    for days in [0, 31, -1] {
        config.finishedWindowDays = days
        #expect(config.problems(bundle: english.bundle, locale: english.locale)["finishedWindowDays"] == "Must be a whole number from 1 to 30")
    }
    for days in [1, 30] {
        config.finishedWindowDays = days
        #expect(config.problems(bundle: english.bundle, locale: english.locale).isEmpty)
    }
}

@Test func theRunTimeTakesUnlimitedOrANumberOfHours() throws {
    #expect(EngineConfig(file: settings(#"{"limits":{"maxExecutionHours":"unlimited"}}"#)).maxExecutionHours == nil)
    #expect(EngineConfig(file: settings(#"{"limits":{"maxExecutionHours":8}}"#)).maxExecutionHours == 8)
}

@Test func anUndeclaredOrchestratorProfileStaysOnTheListUntilAnotherIsPicked() throws {
    let identity = EngineIdentity(config: settings(#"{"profiles":{"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#))
    #expect(identity.undeclared == "gone" && identity.choices == ["bot", "gone"] && identity.current == "gone")
}

@Test func theOrchestratorChoiceListsTheDefaultFirst() {
    #expect(EngineIdentity.options(nil, bundle: english.bundle, locale: english.locale).map(\.title) == ["Same as the Author"])
}
