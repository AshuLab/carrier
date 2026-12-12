import Foundation
import Testing
@testable import CarrierCore

private func facts(running: Bool, version: String? = nil) -> HostFacts {
    var facts = HostFacts()
    facts.hostRunning = running
    facts.hostVersion = version
    return facts
}

@Test func theServerIsReadingUntilTheSocketHasSaidAnythingAndThenRunningOrStopped() {
    #expect(serverStatus(facts: nil, starting: false, stopping: false) == .reading)
    #expect(serverStatus(facts: facts(running: true), starting: false, stopping: false) == .running)
    #expect(serverStatus(facts: facts(running: false), starting: false, stopping: false) == .stopped)
}

@Test func whatTheAppIsDoingWinsOverWhatTheSocketSaidUntilTheServerAnswersOrStops() {
    // started by the app and not answering yet
    #expect(serverStatus(facts: facts(running: false), starting: true, stopping: false) == .starting)
    #expect(serverStatus(facts: nil, starting: true, stopping: false) == .starting)
    // it answered while the app was starting it: it is running
    #expect(serverStatus(facts: facts(running: true), starting: true, stopping: false) == .running)
    // being stopped, it still answers until it goes
    #expect(serverStatus(facts: facts(running: true), starting: false, stopping: true) == .stopping)
}

@Test func onlyARunningServerIsGoodAndOnlyAStoppedOneIsBad() {
    #expect(serverTone(.running) == .good && serverTone(.stopped) == .bad)
    #expect([ServerStatus.reading, .starting, .stopping].allSatisfy { serverTone($0) == .pending })
}

@Test func theStateIsAWordAndTheRowOfTheSidebarAddsTheVersionOnlyWhileItRuns() {
    #expect(serverStatusWord(.running, bundle: english.bundle, locale: english.locale) == "Running")
    #expect(serverStatusWord(.stopped, bundle: spanish.bundle, locale: spanish.locale) == "Detenido")
    #expect(serverBlockLine(.running, version: "0.26.0", bundle: english.bundle, locale: english.locale) == "Running · 0.26.0")
    #expect(serverBlockLine(.running, version: "0.26.0", bundle: spanish.bundle, locale: spanish.locale) == "En marcha · 0.26.0")
    #expect(serverBlockLine(.running, version: nil, bundle: english.bundle, locale: english.locale) == "Running")
    #expect(serverBlockLine(.running, version: " ", bundle: english.bundle, locale: english.locale) == "Running")
    #expect(serverBlockLine(.stopped, version: "0.26.0", bundle: english.bundle, locale: english.locale) == "Stopped")
    #expect(serverBlockLine(.starting, version: "0.26.0", bundle: english.bundle, locale: english.locale) == "Starting…")
}

@Test func thePagesFirstRowSaysWhatARunningAndAStoppedServerMeanForTheSessions() {
    #expect(serverStatusDetail(.running, bundle: english.bundle, locale: english.locale) == "Running. The sessions of this Mac are available.")
    #expect(serverStatusDetail(.stopped, bundle: english.bundle, locale: english.locale) == "Stopped. The sessions of this Mac are not available.")
    #expect(serverStatusDetail(.stopped, bundle: spanish.bundle, locale: spanish.locale) == "Detenido. Las sesiones de esta Mac no están disponibles.")
    #expect(serverStatusDetail(.starting, bundle: english.bundle, locale: english.locale) == "Starting…")
    #expect(serverStatusDetail(.stopping, bundle: english.bundle, locale: english.locale) == "Stopping…")
    #expect(serverStatusDetail(.reading, bundle: english.bundle, locale: english.locale) == "Looking…")
}

@Test func theServersVersionIsComparedWithTheAppsNumberByNumber() {
    #expect(serverCompatibility(hostVersion: "0.26.0", appVersion: "0.26.0") == .compatible)
    #expect(serverCompatibility(hostVersion: "0.26", appVersion: "0.26.0") == .compatible)
    #expect(serverCompatibility(hostVersion: "0.25.3", appVersion: "0.26.0") == .older)
    #expect(serverCompatibility(hostVersion: "0.9.0", appVersion: "0.10.0") == .older)
    #expect(serverCompatibility(hostVersion: "1.0.0", appVersion: "0.26.0") == .newer)
    #expect(serverCompatibility(hostVersion: "0.26.1", appVersion: "0.26.0") == .newer)
}

@Test func aVersionThatCannotBeReadOnEitherSideIsNeitherOlderNorNewer() {
    #expect(serverCompatibility(hostVersion: nil, appVersion: "0.26.0") == .unreadable)
    #expect(serverCompatibility(hostVersion: "unknown", appVersion: "0.26.0") == .unreadable)
    #expect(serverCompatibility(hostVersion: "0.26.0-beta", appVersion: "0.26.0") == .unreadable)
    #expect(serverCompatibility(hostVersion: "0.26.0", appVersion: "") == .unreadable)
}

@Test func theCompatibilityAndTheOtherValuesAreWordsInBothLanguages() {
    #expect(serverCompatibilityWord(.compatible, bundle: english.bundle, locale: english.locale) == "Compatible")
    #expect(serverCompatibilityWord(.older, bundle: english.bundle, locale: english.locale) == "Older than the app. Restart it.")
    #expect(serverCompatibilityWord(.older, bundle: spanish.bundle, locale: spanish.locale) == "Más antigua que la app. Reinicialo.")
    #expect(serverCompatibilityWord(.newer, bundle: english.bundle, locale: english.locale) == "Newer than the app")
    #expect(serverCompatibilityWord(.unreadable, bundle: english.bundle, locale: english.locale) == "—")
    #expect(serverSessionsValue(working: 1, total: 3, bundle: english.bundle, locale: english.locale) == "1 working · 3 in total")
    #expect(serverSessionsValue(working: 1, total: 3, bundle: spanish.bundle, locale: spanish.locale) == "1 trabajando · 3 en total")
    #expect(serverSessionsValue(working: nil, total: nil, bundle: english.bundle, locale: english.locale) == "—")
    #expect(serverInstalledValue("0.26.0") == "0.26.0")
    #expect(serverInstalledValue(nil, bundle: english.bundle, locale: english.locale) == "—")
}

@Test func theServerStatusLineShowsVersionAndCompatibilityInlineWhileRunning() {
    #expect(serverStatusLine(.running, version: "0.32.0", appVersion: "0.32.0", bundle: english.bundle, locale: english.locale)
        == "Running · Version 0.32.0 (Compatible)")
    #expect(serverStatusLine(.running, version: "0.32.0", appVersion: "0.32.0", bundle: spanish.bundle, locale: spanish.locale)
        == "En marcha · Versión 0.32.0 (Compatible)")
    #expect(serverStatusLine(.running, version: "0.31.0", appVersion: "0.32.0", bundle: english.bundle, locale: english.locale)
        == "Running · Version 0.31.0 (Older than the app. Restart it.)")
    #expect(serverStatusLine(.running, version: "unknown", appVersion: "0.32.0", bundle: english.bundle, locale: english.locale)
        == "Running · Version unknown")
    #expect(serverStatusLine(.stopped, version: nil, appVersion: "0.32.0", bundle: english.bundle, locale: english.locale)
        == "Stopped. The sessions of this Mac are not available.")
}
